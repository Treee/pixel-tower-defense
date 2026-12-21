#[compute]
#version 450
// Pixel horde prototype: every pixel holds a stack of 0..max_stack enemies of one kind, like a
// rubble pile. Enemies step one at a time toward the core down a distance field, with jitter;
// crowded stacks push out to emptier neighbors, so piles only build where the horde is blocked.
// Moves are resolved in three passes so no enemy is lost or doubled when several pixels want
// the same target: PROPOSE (each stack picks a neighbor), ACCEPT (each pixel takes what fits,
// same kind only), APPLY (both sides apply the accepted moves, then spawn, burn, eat at the core).

layout(local_size_x = 8, local_size_y = 8) in;

const int MODE_GENERATE = 0;
const int MODE_RELAX = 1;
const int MODE_PROPOSE = 2;
const int MODE_ACCEPT = 3;
const int MODE_APPLY = 4;
const int MODE_RENDER = 5;
const int MODE_PAINT = 6;

const float INF_DIST = 1.0e9;
const float ROCK = -1.0;
const int MAX_SOURCES = 16;

const uint KIND_PLAIN = 0u;
const uint KIND_FIRE = 1u;
const uint KIND_FROST = 2u;
const uint KIND_LIGHTNING = 3u;
const uint KIND_ACID = 4u;
const uint KIND_POISON = 5u;
const uint SPECIAL_KINDS = 5u;

const uint INTENT_VALID = 0x80000000u;

// Eight neighbors round the circle: the opposite of d is (d + 4) & 7.
const ivec2 DIRS[8] = ivec2[8](ivec2(1, 0), ivec2(1, 1), ivec2(0, 1), ivec2(-1, 1),
		ivec2(-1, 0), ivec2(-1, -1), ivec2(0, -1), ivec2(1, -1));

// solid: ROCK (-1) = rock, 0 = open floor, > 0 = wall with that many HP.
layout(set = 0, binding = 0, std430) restrict buffer Solid { float solid[]; };
// A pixel's stack: count in bits 0-7, kind in bits 8-11.
layout(set = 0, binding = 1, std430) restrict buffer CellsIn { uint cells_in[]; };
layout(set = 0, binding = 2, std430) restrict buffer CellsOut { uint cells_out[]; };
layout(set = 0, binding = 3, std430) restrict buffer DistIn { float dist_in[]; };
layout(set = 0, binding = 4, std430) restrict buffer DistOut { float dist_out[]; };
// A stack's move this tick: INTENT_VALID | kind << 8 | amount << 3 | direction (0 = none).
layout(set = 0, binding = 5, std430) restrict buffer Intent { uint intent[]; };
// Which neighbors' moves this pixel accepted: bit d = the neighbor at DIRS[d].
layout(set = 0, binding = 6, std430) restrict buffer Accepted { uint accepted[]; };
// Corpses left where enemies burned (fades slowly).
layout(set = 0, binding = 7, std430) restrict buffer Gore { float gore[]; };
// Flame intensity on each pixel this tick (0..1), for the render.
layout(set = 0, binding = 8, std430) restrict buffer Flame { float flame[]; };
// Flamethrowers: x, y, range, hp (hp <= 0 = destroyed or empty slot).
layout(set = 0, binding = 9, std430) restrict buffer Flamers { vec4 flamers[]; };
// Spawn points: x, y, radius, share of the spawn rate.
layout(set = 0, binding = 10, std430) restrict buffer Sources { vec4 sources[]; };
// 0 kills, 1 core hits, 2 alive, 3 spawned, 4 wall pixels lost.
layout(set = 0, binding = 11, std430) restrict buffer Stats { uint stats[]; };
layout(set = 0, binding = 12, rgba8) uniform restrict writeonly image2D render_out;

layout(push_constant, std430) uniform Params {
	int mode;
	int size;
	uint tick;
	float time;

	vec2 core;
	float core_radius;
	float crowd;

	uint max_stack;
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
	float special_share;

	float wall_hp;
	int paint_kind;
	float clear_radius;
	float tunnel_width;

	float jitter;
	float move_chance;
	float pad0;
	float pad1;
} p;

shared uint s_kills[64];
shared uint s_core[64];
shared uint s_alive[64];
shared uint s_spawned[64];

// --- Noise and randomness ------------------------------------------------------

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

uint pcg(uint v) {
	uint state = v * 747796405u + 2891336453u;
	uint word = ((state >> ((state >> 28u) + 4u)) ^ state) * 277803737u;
	return (word >> 22u) ^ word;
}

// A different random number per pixel, tick and salt.
uint rand_u(ivec2 c, uint salt) {
	uint frame = pcg(p.tick * 8u + salt + p.seed * 1013u);
	return pcg((uint(c.x) + uint(c.y) * 65536u) ^ frame);
}

float rand01(ivec2 c, uint salt) {
	return float(rand_u(c, salt) >> 8u) / 16777216.0;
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

bool in_core(ivec2 c) {
	return length(vec2(c) - p.core) < p.core_radius;
}

float dist_at(ivec2 c) {
	return in_map(c) ? dist_in[idx(c)] : INF_DIST;
}

uint count_of(uint cell) {
	return cell & 0xFFu;
}

uint kind_of(uint cell) {
	return (cell >> 8u) & 0xFu;
}

uint make_cell(uint count, uint kind) {
	return count == 0u ? 0u : (count | (kind << 8u));
}

// --- Kinds: each special has one trait -------------------------------------------

// Lightning runs, frost crawls.
float kind_speed(uint kind) {
	if (kind == KIND_LIGHTNING) return 1.6;
	if (kind == KIND_FROST) return 0.7;
	return 1.0;
}

// Share of flame damage taken: fire barely burns, frost resists a little.
float kind_flame_taken(uint kind) {
	if (kind == KIND_FIRE) return 0.2;
	if (kind == KIND_FROST) return 0.6;
	return 1.0;
}

// Acid eats walls four times as fast.
float kind_wall_bite(uint kind) {
	return kind == KIND_ACID ? 4.0 : 1.0;
}

vec3 kind_color(uint kind) {
	if (kind == KIND_FIRE) return vec3(1.0, 0.42, 0.12);
	if (kind == KIND_FROST) return vec3(0.42, 0.78, 1.0);
	if (kind == KIND_LIGHTNING) return vec3(1.0, 0.93, 0.3);
	if (kind == KIND_ACID) return vec3(0.45, 1.0, 0.28);
	if (kind == KIND_POISON) return vec3(0.78, 0.35, 1.0);
	return vec3(0.86, 0.84, 0.8);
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
	cells_in[i] = 0u;
	cells_out[i] = 0u;
	float d = in_core(c) ? 0.0 : INF_DIST;
	dist_in[i] = d;
	dist_out[i] = d;
	intent[i] = 0u;
	accepted[i] = 0u;
	gore[i] = 0.0;
	flame[i] = 0.0;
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
	if (in_core(c)) {
		dist_out[i] = 0.0;
		return;
	}
	float cost = s > 0.0 ? p.wall_cost : 1.0;
	float best = INF_DIST;
	for (int d = 0; d < 8; d++) {
		float step_len = (d & 1) == 1 ? 1.41421 : 1.0;
		best = min(best, dist_at(c + DIRS[d]) + step_len * cost);
	}
	dist_out[i] = min(best, INF_DIST);
}

// Can a stack of [kind] step from c onto n? Open floor holding nothing or the same kind with room.
bool can_enter(ivec2 c, int d, uint kind) {
	ivec2 n = c + DIRS[d];
	if (!is_open(n)) {
		return false;
	}
	// No squeezing diagonally between two rock corners.
	if ((d & 1) == 1 && !is_open(c + ivec2(DIRS[d].x, 0)) && !is_open(c + ivec2(0, DIRS[d].y))) {
		return false;
	}
	if (in_core(n)) {
		return true;
	}
	uint other = cells_in[idx(n)];
	return count_of(other) == 0u || (kind_of(other) == kind && count_of(other) < p.max_stack);
}

// Each stack picks one neighbor to send an enemy to: downhill toward the core, toward emptier
// pixels, with jitter so the horde seethes instead of marching in lines.
void propose(ivec2 c) {
	int i = idx(c);
	intent[i] = 0u;
	uint cell = cells_in[i];
	uint n = count_of(cell);
	float here = dist_in[i];
	if (n == 0u || solid[i] != 0.0 || here >= INF_DIST * 0.5) {
		return;
	}
	uint kind = kind_of(cell);
	float fullness = float(n) / float(p.max_stack);
	float chance = p.move_chance * kind_speed(kind) * (0.6 + 0.4 * fullness);
	if (rand01(c, 1u) >= chance) {
		return;
	}
	int best = -1;
	float best_score = 0.0;
	for (int d = 0; d < 8; d++) {
		if (!can_enter(c, d, kind)) {
			continue;
		}
		ivec2 nb = c + DIRS[d];
		float other_count = in_core(nb) ? 0.0 : float(count_of(cells_in[idx(nb)]));
		float score = (dist_in[idx(nb)] - here) + p.crowd * (other_count - float(n));
		score -= p.jitter * rand01(c, 2u + uint(d));
		if (score < best_score) {
			best_score = score;
			best = d;
		}
	}
	if (best >= 0) {
		intent[i] = INTENT_VALID | (kind << 8u) | (1u << 3u) | uint(best);
	}
}

// Each open pixel takes the moves aimed at it, in a random order each tick, while they fit:
// an empty pixel takes the first kind that arrives, then only that kind, up to max_stack.
// The core takes everything.
void accept(ivec2 c) {
	int i = idx(c);
	accepted[i] = 0u;
	if (solid[i] != 0.0) {
		return;
	}
	uint cell = cells_in[i];
	uint taken = count_of(cell);
	uint kind = kind_of(cell);
	bool has_kind = taken > 0u;
	bool core_cell = in_core(c);
	uint start = rand_u(c, 3u) & 7u;
	uint mask = 0u;
	for (uint k = 0u; k < 8u; k++) {
		uint d = (start + k) & 7u;
		ivec2 nb = c + DIRS[d];
		if (!in_map(nb)) {
			continue;
		}
		uint it = intent[idx(nb)];
		// The neighbor at DIRS[d] reaches us by moving the opposite way.
		if ((it & INTENT_VALID) == 0u || (it & 7u) != ((d + 4u) & 7u)) {
			continue;
		}
		uint amount = (it >> 3u) & 31u;
		uint their_kind = (it >> 8u) & 15u;
		if (core_cell) {
			mask |= 1u << d;
			continue;
		}
		if (!has_kind) {
			kind = their_kind;
			has_kind = true;
		}
		if (their_kind != kind || taken + amount > p.max_stack) {
			continue;
		}
		taken += amount;
		mask |= 1u << d;
	}
	accepted[i] = mask;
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

// Whole enemies from an expected amount: the fraction becomes a chance of one more.
uint stochastic(float amount, ivec2 c, uint salt) {
	float whole = floor(amount);
	return uint(whole) + (rand01(c, salt) < amount - whole ? 1u : 0u);
}

// Applies the accepted moves on both sides, then spawns, eats at the core, burns, and wears
// walls and flamethrowers down under the horde.
void apply(ivec2 c, bool inside) {
	uint killed = 0u;
	uint eaten = 0u;
	uint alive = 0u;
	uint spawned = 0u;
	if (inside) {
		int i = idx(c);
		float s = solid[i];
		flame[i] = 0.0;
		gore[i] *= 0.9997;
		if (s > 0.0) {
			// A wall: the horde pressing on it from every side wears it down.
			float pushing = 0.0;
			for (int d = 0; d < 8; d += 2) {
				ivec2 nb = c + DIRS[d];
				if (in_map(nb)) {
					uint other = cells_in[idx(nb)];
					pushing += float(count_of(other)) * kind_wall_bite(kind_of(other));
				}
			}
			float hp = s - pushing * p.wall_damage;
			if (hp <= 0.0) {
				solid[i] = 0.0;
				atomicAdd(stats[4], 1u);
			} else {
				solid[i] = hp;
			}
			cells_out[i] = 0u;
		} else if (s < 0.0) {
			cells_out[i] = 0u;
		} else {
			uint cell = cells_in[i];
			uint n = count_of(cell);
			uint kind = kind_of(cell);
			uint it = intent[i];
			if ((it & INTENT_VALID) != 0u) {
				uint dir = it & 7u;
				ivec2 target = c + DIRS[dir];
				if ((accepted[idx(target)] & (1u << ((dir + 4u) & 7u))) != 0u) {
					n -= (it >> 3u) & 31u;
				}
			}
			uint mask = accepted[i];
			uint arrived_kind = kind;
			for (uint d = 0u; d < 8u; d++) {
				if ((mask & (1u << d)) != 0u) {
					uint their = intent[idx(c + DIRS[d])];
					n += (their >> 3u) & 31u;
					arrived_kind = (their >> 8u) & 15u;
				}
			}
			if (count_of(cell) == 0u) {
				kind = arrived_kind;
			}
			for (int k = 0; k < p.source_count && k < MAX_SOURCES; k++) {
				vec4 src = sources[k];
				if (length(vec2(c) - src.xy) < src.z && n < p.max_stack) {
					uint add = stochastic(p.spawn_rate * src.w / (3.14159 * src.z * src.z), c, 10u);
					uint spawn_kind = rand01(c, 11u) < p.special_share
							? 1u + min(uint(rand01(c, 12u) * float(SPECIAL_KINDS)), SPECIAL_KINDS - 1u)
							: KIND_PLAIN;
					if (add > 0u && (n == 0u || spawn_kind == kind)) {
						add = min(add, p.max_stack - n);
						kind = spawn_kind;
						n += add;
						spawned += add;
					}
				}
			}
			if (in_core(c)) {
				eaten = n;
				n = 0u;
			}
			float heat = 0.0;
			for (int k = 0; k < p.flamer_count; k++) {
				vec4 f = flamers[k];
				heat = max(heat, flamer_heat(f, c));
				if (f.w > 0.0 && ivec2(round(f.xy)) == c) {
					flamers[k].w = f.w - float(n) * p.flamer_damage;
				}
			}
			if (p.hand_on != 0 && length(vec2(c) - p.hand_pos) < p.hand_radius) {
				heat = 1.0;
			}
			if (heat > 0.0 && n > 0u) {
				float expected = (p.flame_flat + p.flame_frac * float(n)) * (0.4 + 0.6 * heat);
				uint burned = min(n, stochastic(expected * kind_flame_taken(kind), c, 13u));
				n -= burned;
				killed = burned;
				gore[i] = min(gore[i] + float(burned) * 0.04, 1.5);
			}
			flame[i] = heat;
			cells_out[i] = make_cell(n, kind);
			alive = n;
		}
	}
	uint lane = gl_LocalInvocationIndex;
	s_kills[lane] = killed;
	s_core[lane] = eaten;
	s_alive[lane] = alive;
	s_spawned[lane] = spawned;
	barrier();
	if (lane == 0u) {
		uint k = 0u, e = 0u, a = 0u, sp = 0u;
		for (int n = 0; n < 64; n++) {
			k += s_kills[n];
			e += s_core[n];
			a += s_alive[n];
			sp += s_spawned[n];
		}
		atomicAdd(stats[0], k);
		atomicAdd(stats[1], e);
		atomicAdd(stats[2], a);
		atomicAdd(stats[3], sp);
	}
}

void paint(ivec2 c) {
	if (length(vec2(c) - p.hand_pos) > p.hand_radius) {
		return;
	}
	int i = idx(c);
	if (p.paint_kind == 0 && solid[i] == 0.0) {
		solid[i] = p.wall_hp;
		cells_in[i] = 0u;
	} else if (p.paint_kind == 1 && solid[i] > 0.0) {
		solid[i] = 0.0;
	}
}

// --- Render: one sim pixel is one screen pixel group, drawn as what it is --------

vec3 floor_color(ivec2 c) {
	float n = hash12(vec2(c) * 0.7 + 3.0);
	return vec3(0.075, 0.068, 0.085) * (0.85 + 0.3 * n);
}

vec3 rock_color(ivec2 c) {
	float n = fbm(vec2(c) / 9.0) * 0.6 + hash12(vec2(c)) * 0.4;
	return mix(vec3(0.2, 0.17, 0.16), vec3(0.38, 0.32, 0.27), n);
}

void render(ivec2 c) {
	int i = idx(c);
	float sol = solid[i];
	vec3 color;
	if (sol < 0.0) {
		color = rock_color(c);
	} else if (sol > 0.0) {
		float mortar = ((c.y & 1) == 0 && ((c.x + c.y / 2) & 1) == 0) ? 0.75 : 1.0;
		color = vec3(0.5, 0.52, 0.58) * mortar * (0.35 + 0.65 * clamp(sol / p.wall_hp, 0.0, 1.0));
	} else {
		uint cell = cells_out[i];
		uint n = count_of(cell);
		color = floor_color(c);
		color = mix(color, vec3(0.3, 0.03, 0.04), clamp(gore[i], 0.0, 1.0) * 0.75);
		if (n > 0u) {
			float fullness = float(n) / float(p.max_stack);
			if (p.view_mode == 1) {
				color = mix(vec3(0.2, 0.1, 0.5), vec3(1.0, 0.9, 0.3), fullness);
			} else {
				// A lone enemy is a dim dot, a full stack shines; a faint shimmer keeps it alive.
				float shimmer = 0.92 + 0.16 * rand01(c, 20u);
				color = kind_color(kind_of(cell)) * (0.4 + 0.6 * fullness) * shimmer;
			}
		}
		float heat = flame[i];
		if (heat > 0.0) {
			float flicker = rand01(c, 21u);
			vec3 fire = mix(vec3(0.9, 0.25, 0.05), vec3(1.0, 0.85, 0.35), flicker * heat);
			color = mix(color, fire, clamp(heat * (0.25 + 0.4 * flicker), 0.0, 0.8));
		}
	}
	float core_r = length(vec2(c) - p.core);
	if (core_r < p.core_radius) {
		float pulse = 0.5 + 0.5 * sin(p.time * 3.0 - core_r * 0.6);
		color = mix(vec3(0.15, 0.6, 0.75), vec3(0.6, 0.95, 1.0), pulse * (1.0 - core_r / p.core_radius));
	}
	imageStore(render_out, c, vec4(color, 1.0));
}

void main() {
	ivec2 c = ivec2(gl_GlobalInvocationID.xy);
	if (p.mode == MODE_APPLY) {
		// Every thread reaches the barrier inside apply, so no early return here.
		apply(c, in_map(c));
		return;
	}
	if (!in_map(c)) {
		return;
	}
	if (p.mode == MODE_GENERATE) {
		generate(c);
	} else if (p.mode == MODE_RELAX) {
		relax(c);
	} else if (p.mode == MODE_PROPOSE) {
		propose(c);
	} else if (p.mode == MODE_ACCEPT) {
		accept(c);
	} else if (p.mode == MODE_RENDER) {
		render(c);
	} else if (p.mode == MODE_PAINT) {
		paint(c);
	}
}
