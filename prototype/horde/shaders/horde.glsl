#[compute]
#version 450
// Billion horde prototype: the horde is a density field (enemies per pixel) that flows down a
// distance-to-core field like a fluid, piles up against walls and presses on them, and burns
// away under flamethrowers. One shader, one pass per `mode` (push constant), all passes sharing
// the same bindings so every uniform set has the same layout.

layout(local_size_x = 8, local_size_y = 8) in;

const int MODE_GENERATE = 0;
const int MODE_RELAX = 1;
const int MODE_FLUX = 2;
const int MODE_GATHER = 3;
const int MODE_RENDER = 4;
const int MODE_PAINT = 5;

const float INF_DIST = 1.0e9;
const float ROCK = -1.0;
const int MAX_SOURCES = 16;

// solid: ROCK (-1) = rock, 0 = open floor, > 0 = wall with that many HP.
layout(set = 0, binding = 0, std430) restrict buffer Solid { float solid[]; };
layout(set = 0, binding = 1, std430) restrict buffer DensIn { float dens_in[]; };
layout(set = 0, binding = 2, std430) restrict buffer DensOut { float dens_out[]; };
layout(set = 0, binding = 3, std430) restrict buffer DistIn { float dist_in[]; };
layout(set = 0, binding = 4, std430) restrict buffer DistOut { float dist_out[]; };
// Outflow of each pixel this tick toward +x, -x, +y, -y.
layout(set = 0, binding = 5, std430) restrict buffer Flux { vec4 flux[]; };
// Corpses left where enemies burned (fades slowly).
layout(set = 0, binding = 6, std430) restrict buffer Gore { float gore[]; };
// Flame intensity on each pixel this tick (0..1), for the render.
layout(set = 0, binding = 7, std430) restrict buffer Flame { float flame[]; };
// Flamethrowers: x, y, range, hp (hp <= 0 = destroyed or empty slot).
layout(set = 0, binding = 8, std430) restrict buffer Flamers { vec4 flamers[]; };
// Spawn points: x, y, radius, share of the spawn rate.
layout(set = 0, binding = 9, std430) restrict buffer Sources { vec4 sources[]; };
// 0 kills x4, 1 core hits x4, 2 alive, 3 spawned x4, 4 wall pixels lost.
layout(set = 0, binding = 10, std430) restrict buffer Stats { uint stats[]; };
layout(set = 0, binding = 11, rgba8) uniform restrict writeonly image2D render_out;

layout(push_constant, std430) uniform Params {
	int mode;
	int size;
	int render_scale;
	float time;

	vec2 core;
	float core_radius;
	float pressure;

	float flow_rate;
	float spawn_rate;
	int source_count;
	int flamer_count;

	float flame_frac;
	float flame_flat;
	float wall_damage;
	float wall_cost;

	vec2 hand_pos;
	float hand_radius;
	int hand_on;

	uint seed;
	int view_mode;
	float flamer_damage;
	float creature_size;

	float wall_hp;
	int paint_kind;
	float clear_radius;
	float tunnel_width;
} p;

shared float s_kills[64];
shared float s_core[64];
shared float s_alive[64];
shared float s_spawned[64];

// --- Noise -------------------------------------------------------------------

float hash12(vec2 v) {
	vec3 q = fract(vec3(v.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float value_noise(vec2 v) {
	vec2 i = floor(v);
	vec2 f = fract(v);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 v) {
	float sum = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 4; i++) {
		sum += value_noise(v) * amp;
		v = v * 2.03 + vec2(17.1, 9.7);
		amp *= 0.5;
	}
	return sum / 0.9375;
}

// --- Helpers -------------------------------------------------------------------

int idx(ivec2 c) {
	return c.y * p.size + c.x;
}

bool in_map(ivec2 c) {
	return c.x >= 0 && c.y >= 0 && c.x < p.size && c.y < p.size;
}

bool is_open(ivec2 c) {
	return in_map(c) && solid[idx(c)] == 0.0;
}

float dist_at(ivec2 c) {
	return in_map(c) ? dist_in[idx(c)] : INF_DIST;
}

// Downhill direction of the distance field at c (toward the core); zero if flat or walled in.
vec2 downhill(ivec2 c) {
	float here = dist_at(c);
	if (here >= INF_DIST * 0.5) {
		return vec2(0.0);
	}
	float l = dist_at(c + ivec2(-1, 0));
	float r = dist_at(c + ivec2(1, 0));
	float u = dist_at(c + ivec2(0, -1));
	float d = dist_at(c + ivec2(0, 1));
	l = l >= INF_DIST * 0.5 ? here : l;
	r = r >= INF_DIST * 0.5 ? here : r;
	u = u >= INF_DIST * 0.5 ? here : u;
	d = d >= INF_DIST * 0.5 ? here : d;
	vec2 g = vec2(r - l, d - u);
	float len = length(g);
	return len > 1.0e-4 ? -g / len : vec2(0.0);
}

float segment_distance(vec2 q, vec2 a, vec2 b) {
	vec2 ab = b - a;
	float t = clamp(dot(q - a, ab) / dot(ab, ab), 0.0, 1.0);
	return length(q - (a + ab * t));
}

// --- Passes --------------------------------------------------------------------

// Caverns from low-frequency noise, winding worm tunnels from a noise ridge, and one wobbly
// tunnel from every spawn point to the core so each source can reach it.
void generate(ivec2 c) {
	int i = idx(c);
	vec2 q = vec2(c);
	vec2 off = vec2(float(p.seed % 1000u), float((p.seed / 1000u) % 1000u)) * 7.31;
	bool open = fbm(q / 70.0 + off) > 0.62;
	open = open || abs(fbm(q / 55.0 + off + 31.0) - 0.5) < 0.022;
	vec2 warped = q + (vec2(fbm(q / 40.0 + off + 5.0), fbm(q / 40.0 + off + 77.0)) - 0.5) * 50.0;
	for (int s = 0; s < p.source_count && s < MAX_SOURCES; s++) {
		float width = p.tunnel_width * (0.7 + 0.6 * fbm(q / 25.0 + float(s) * 13.0));
		if (segment_distance(warped, sources[s].xy, p.core) < width) {
			open = true;
		}
		if (length(q - sources[s].xy) < sources[s].z + 4.0) {
			open = true;
		}
	}
	open = open || length(q - p.core) < p.clear_radius;
	if (c.x < 2 || c.y < 2 || c.x >= p.size - 2 || c.y >= p.size - 2) {
		open = false;
	}
	solid[i] = open ? 0.0 : ROCK;
	dens_in[i] = 0.0;
	dens_out[i] = 0.0;
	float d = length(q - p.core) < p.core_radius ? 0.0 : INF_DIST;
	dist_in[i] = d;
	dist_out[i] = d;
	gore[i] = 0.0;
	flame[i] = 0.0;
	flux[i] = vec4(0.0);
}

// One step of the distance-to-core field: cheapest neighbor plus this pixel's cost. Walls are
// passable at a high cost, so a horde with no way round heads for the wall and piles on it.
void relax(ivec2 c) {
	int i = idx(c);
	float s = solid[i];
	if (s < 0.0) {
		dist_out[i] = INF_DIST;
		return;
	}
	if (length(vec2(c) - p.core) < p.core_radius) {
		dist_out[i] = 0.0;
		return;
	}
	float cost = s > 0.0 ? p.wall_cost : 1.0;
	float best = INF_DIST;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			if (x == 0 && y == 0) {
				continue;
			}
			float step_len = (x != 0 && y != 0) ? 1.41421 : 1.0;
			best = min(best, dist_at(c + ivec2(x, y)) + step_len * cost);
		}
	}
	dist_out[i] = min(best, INF_DIST);
}

// How much of this pixel's horde leaves toward each open neighbor: it flows down the
// potential "distance to core + pressure x density", so it runs toward the core and spreads
// sideways where it piles up.
void compute_flux(ivec2 c) {
	int i = idx(c);
	float d = dens_in[i];
	float here = dist_in[i];
	if (d <= 1.0e-4 || solid[i] != 0.0 || here >= INF_DIST * 0.5) {
		flux[i] = vec4(0.0);
		return;
	}
	float potential = here + p.pressure * d;
	ivec2 dirs[4] = ivec2[4](ivec2(1, 0), ivec2(-1, 0), ivec2(0, 1), ivec2(0, -1));
	vec4 w = vec4(0.0);
	for (int k = 0; k < 4; k++) {
		ivec2 n = c + dirs[k];
		if (!is_open(n)) {
			continue;
		}
		int j = idx(n);
		float other = dist_in[j];
		if (other >= INF_DIST * 0.5) {
			continue;
		}
		w[k] = max(potential - (other + p.pressure * dens_in[j]), 0.0);
	}
	float total = w.x + w.y + w.z + w.w;
	if (total <= 0.0) {
		flux[i] = vec4(0.0);
		return;
	}
	float biggest = max(max(w.x, w.y), max(w.z, w.w));
	float share = min(p.flow_rate * biggest, 0.45);
	flux[i] = w / total * d * share;
}

// Flame intensity (0..1) a flamethrower puts on pixel c: a cone aimed upstream (where the
// horde comes from), not through rock or walls.
float flamer_heat(vec4 f, ivec2 c) {
	vec2 to = vec2(c) - f.xy;
	float r = length(to);
	if (f.w <= 0.0 || r > f.z) {
		return 0.0;
	}
	if (r > 1.5) {
		vec2 aim = -downhill(ivec2(round(f.xy)));
		if (aim == vec2(0.0) || dot(to / r, aim) < 0.82) {
			return 0.0;
		}
		vec2 step_dir = to / r;
		for (float t = 1.0; t < r - 0.5; t += 1.0) {
			if (solid[idx(ivec2(round(f.xy + step_dir * t)))] != 0.0) {
				return 0.0;
			}
		}
	}
	return 1.0 - 0.6 * r / f.z;
}

// New density = old - outflow + inflow + spawn; then the core eats what reaches it, flames
// burn it away, and walls and flamethrowers under pressure lose HP.
void gather(ivec2 c, bool inside) {
	float killed = 0.0;
	float eaten = 0.0;
	float alive = 0.0;
	float spawned = 0.0;
	if (inside) {
		int i = idx(c);
		float s = solid[i];
		flame[i] = 0.0;
		gore[i] *= 0.9997;
		if (s > 0.0) {
			// A wall: the horde pressing on it from every side wears it down.
			float pushing = 0.0;
			ivec2 dirs[4] = ivec2[4](ivec2(1, 0), ivec2(-1, 0), ivec2(0, 1), ivec2(0, -1));
			for (int k = 0; k < 4; k++) {
				ivec2 n = c + dirs[k];
				if (in_map(n)) {
					pushing += dens_in[idx(n)];
				}
			}
			float hp = s - pushing * p.wall_damage;
			if (hp <= 0.0) {
				solid[i] = 0.0;
				atomicAdd(stats[4], 1u);
			} else {
				solid[i] = hp;
			}
			dens_out[i] = 0.0;
		} else if (s < 0.0) {
			dens_out[i] = 0.0;
		} else {
			vec4 out_flux = flux[i];
			float nd = dens_in[i] - (out_flux.x + out_flux.y + out_flux.z + out_flux.w);
			if (c.x > 0) nd += flux[idx(c + ivec2(-1, 0))].x;
			if (c.x < p.size - 1) nd += flux[idx(c + ivec2(1, 0))].y;
			if (c.y > 0) nd += flux[idx(c + ivec2(0, -1))].z;
			if (c.y < p.size - 1) nd += flux[idx(c + ivec2(0, 1))].w;
			for (int k = 0; k < p.source_count && k < MAX_SOURCES; k++) {
				vec4 src = sources[k];
				if (length(vec2(c) - src.xy) < src.z) {
					float add = p.spawn_rate * src.w / (3.14159 * src.z * src.z);
					nd += add;
					spawned += add;
				}
			}
			if (length(vec2(c) - p.core) < p.core_radius) {
				eaten = nd;
				nd = 0.0;
			}
			float heat = 0.0;
			for (int k = 0; k < p.flamer_count; k++) {
				vec4 f = flamers[k];
				heat = max(heat, flamer_heat(f, c));
				if (f.w > 0.0 && ivec2(round(f.xy)) == c) {
					flamers[k].w = f.w - nd * p.flamer_damage;
				}
			}
			if (p.hand_on != 0 && length(vec2(c) - p.hand_pos) < p.hand_radius) {
				heat = 1.0;
			}
			if (heat > 0.0 && nd > 0.0) {
				float burned = min(nd, (p.flame_flat + p.flame_frac * nd) * (0.4 + 0.6 * heat));
				nd -= burned;
				killed = burned;
				gore[i] = min(gore[i] + burned * 0.03, 1.5);
			}
			flame[i] = heat;
			nd = max(nd, 0.0);
			dens_out[i] = nd;
			alive = nd;
		}
	}
	uint lane = gl_LocalInvocationIndex;
	s_kills[lane] = killed;
	s_core[lane] = eaten;
	s_alive[lane] = alive;
	s_spawned[lane] = spawned;
	barrier();
	if (lane == 0u) {
		float k = 0.0, e = 0.0, a = 0.0, sp = 0.0;
		for (int n = 0; n < 64; n++) {
			k += s_kills[n];
			e += s_core[n];
			a += s_alive[n];
			sp += s_spawned[n];
		}
		atomicAdd(stats[0], uint(round(k * 4.0)));
		atomicAdd(stats[1], uint(round(e * 4.0)));
		atomicAdd(stats[2], uint(round(a)));
		atomicAdd(stats[3], uint(round(sp * 4.0)));
	}
}

void paint(ivec2 c) {
	if (length(vec2(c) - p.hand_pos) > p.hand_radius) {
		return;
	}
	int i = idx(c);
	if (p.paint_kind == 0 && solid[i] == 0.0) {
		solid[i] = p.wall_hp;
		dens_in[i] = 0.0;
	} else if (p.paint_kind == 1 && solid[i] > 0.0) {
		solid[i] = 0.0;
	}
}

// --- Render --------------------------------------------------------------------

vec3 floor_color(ivec2 c) {
	float n = hash12(vec2(c) * 0.7 + 3.0);
	return vec3(0.075, 0.068, 0.085) * (0.85 + 0.3 * n);
}

vec3 rock_color(ivec2 c) {
	float n = fbm(vec2(c) / 9.0) * 0.6 + hash12(vec2(c)) * 0.4;
	return mix(vec3(0.2, 0.17, 0.16), vec3(0.38, 0.32, 0.27), n);
}

// Heading of the flow snapped to 8 directions: neighboring pixels then share exactly the same
// frame, so a bug stays whole instead of every pixel sampling a different one.
float snapped_heading(vec2 flow) {
	return flow == vec2(0.0) ? 0.0 : round(atan(flow.y, flow.x) / 0.785398) * 0.785398;
}

// One creature layer. Bugs ride in lanes along the flow; every lane has its own speed and
// spacing, so neighbors overtake each other instead of sliding past as one patterned sheet.
// Returns the color with alpha 1 where this pixel is part of a bug, else alpha 0.
vec4 creature(vec2 s, float heading, float density, float layer) {
	float threshold = density - layer * 1.5;
	if (threshold <= 0.0) {
		return vec4(0.0);
	}
	vec2 fwd = vec2(cos(heading), sin(heading));
	vec2 side = vec2(-fwd.y, fwd.x);
	vec2 g = s / p.creature_size;
	float across = dot(g, side) + layer * 0.5;
	float lane = floor(across);
	float lane_hash = hash12(vec2(lane, layer * 7.0 + heading * 3.0));
	float speed = 0.5 + 1.6 * lane_hash;
	float along = dot(g, fwd) - mod(p.time * speed, 1000.0) + lane_hash * 17.0;
	// Uneven spacing within a lane: cells are 1 to 1.6 bugs long.
	float spacing = 1.0 + 0.6 * hash12(vec2(lane, 5.0 + layer));
	float slot = floor(along / spacing);
	vec2 cell = vec2(slot, lane);
	float h = hash12(cell + layer * 41.0 + float(p.seed % 977u));
	// Never a full grid: gaps show the packed mass below.
	if (h > clamp(threshold, 0.0, 0.75)) {
		return vec4(0.0);
	}
	float size = 0.75 + 0.35 * hash12(cell + 51.0);
	vec2 l = vec2((fract(along / spacing) - 0.5) * spacing, fract(across) - 0.5);
	// Each bug sways side to side and jostles back and forth on its own beat.
	float beat = p.time * (2.0 + 3.0 * hash12(cell + 61.0)) + h * 30.0;
	l -= vec2(sin(beat * 0.7) * 0.12, sin(beat) * 0.1 + (hash12(cell + 13.0) - 0.5) * 0.2);
	l /= size;
	// Tilt: a fixed lean per bug plus the sway.
	float tilt = (hash12(cell + 29.0) - 0.5) * 0.9 + sin(beat) * 0.25;
	float u = l.x * cos(tilt) + l.y * sin(tilt);
	float w = -l.x * sin(tilt) + l.y * cos(tilt);
	float wiggle = sin(p.time * 16.0 + h * 40.0);
	vec3 shell = mix(vec3(0.3, 0.12, 0.22), vec3(0.42, 0.3, 0.12), hash12(cell + 3.0));
	shell *= 0.8 + 0.4 * h;
	// Head with a glinting eye, then the body, then legs that scuttle.
	if (length(vec2(u - 0.27, w)) < 0.13) {
		bool eye = abs(w) < 0.06 && u > 0.33;
		return vec4(eye ? vec3(0.75, 0.2, 0.12) : shell * 0.55, 1.0);
	}
	if ((u / 0.3) * (u / 0.3) + (w / 0.19) * (w / 0.19) < 1.0) {
		float shine = w < -0.05 ? 1.25 : 1.0;
		return vec4(shell * shine, 1.0);
	}
	float leg_u = u + wiggle * 0.06 * sign(w);
	if (abs(w) > 0.17 && abs(w) < 0.34 && abs(leg_u) < 0.22 && fract(leg_u * 3.3 + 0.5) < 0.4) {
		return vec4(shell * 0.45, 1.0);
	}
	return vec4(0.0);
}

void render(ivec2 q) {
	vec2 s = (vec2(q) + 0.5) / float(p.render_scale);
	ivec2 c = ivec2(floor(s));
	if (!in_map(c)) {
		return;
	}
	int i = idx(c);
	float sol = solid[i];
	vec3 color;
	if (sol < 0.0) {
		color = rock_color(c);
	} else if (sol > 0.0) {
		vec2 brick = fract(s / vec2(2.0, 1.0) + vec2(floor(s.y) * 0.5, 0.0));
		float mortar = (brick.x < 0.12 || brick.y < 0.15) ? 0.7 : 1.0;
		color = vec3(0.5, 0.52, 0.58) * mortar * (0.35 + 0.65 * clamp(sol / p.wall_hp, 0.0, 1.0));
	} else {
		float d = dens_out[i];
		color = floor_color(c);
		color = mix(color, vec3(0.3, 0.03, 0.04), clamp(gore[i], 0.0, 1.0) * 0.75);
		if (p.view_mode == 1) {
			float v = clamp(log(1.0 + d) / log(1.0 + 500.0), 0.0, 1.0);
			color = mix(color, mix(vec3(0.2, 0.1, 0.5), vec3(1.0, 0.9, 0.3), v), d > 0.01 ? 0.4 + 0.6 * v : 0.0);
		} else if (d > 0.01) {
			float heading = snapped_heading(downhill(c));
			vec2 fwd = vec2(cos(heading), sin(heading));
			// Packed bodies under the visible bugs: the denser, the more it is a crawling mass,
			// lumpy and drifting along the flow rather than one flat color.
			float lumps = fbm(s * 1.3 - fwd * mod(p.time * 1.1, 1000.0));
			vec3 mass = vec3(0.13, 0.06, 0.09) * (0.55 + 0.9 * lumps);
			color = mix(color, mass, smoothstep(1.5, 25.0, d));
			for (float layer = 0.0; layer < 2.0; layer += 1.0) {
				vec4 bug = creature(s, heading, d, layer);
				if (bug.a > 0.0) {
					color = bug.rgb;
				}
			}
			// A seething mass: eyes glint in the dark.
			float glint = hash12(vec2(q) + floor(p.time * 7.0) * 17.0);
			if (glint < 0.008 * smoothstep(25.0, 300.0, d)) {
				color = vec3(1.0, 0.35, 0.15);
			}
		}
		float heat = flame[i];
		if (heat > 0.0) {
			float flicker = hash12(vec2(q) * 0.5 + floor(p.time * 20.0) * 3.1);
			vec3 fire = mix(vec3(0.9, 0.25, 0.05), vec3(1.0, 0.85, 0.35), flicker * heat);
			color = mix(color, fire, clamp(heat * (0.35 + 0.5 * flicker), 0.0, 0.9));
		}
	}
	float core_r = length(s - p.core);
	if (core_r < p.core_radius) {
		float pulse = 0.5 + 0.5 * sin(p.time * 3.0 - core_r * 0.6);
		color = mix(vec3(0.15, 0.6, 0.75), vec3(0.6, 0.95, 1.0), pulse * (1.0 - core_r / p.core_radius));
	}
	imageStore(render_out, q, vec4(color, 1.0));
}

void main() {
	ivec2 c = ivec2(gl_GlobalInvocationID.xy);
	if (p.mode == MODE_GATHER) {
		// Every thread reaches the barrier inside gather, so no early return here.
		gather(c, in_map(c));
		return;
	}
	if (p.mode == MODE_RENDER) {
		if (c.x < p.size * p.render_scale && c.y < p.size * p.render_scale) {
			render(c);
		}
		return;
	}
	if (!in_map(c)) {
		return;
	}
	if (p.mode == MODE_GENERATE) {
		generate(c);
	} else if (p.mode == MODE_RELAX) {
		relax(c);
	} else if (p.mode == MODE_FLUX) {
		compute_flux(c);
	} else if (p.mode == MODE_PAINT) {
		paint(c);
	}
}
