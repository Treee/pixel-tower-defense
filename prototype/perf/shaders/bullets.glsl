#[compute]
#version 450
// Bullets (prototype, 2026-12-21; DESIGN.md "Underground world, projectiles and erosion"):
// with GpuWorld.bullets on, guns put a bullet in a ring (turrets.glsl fire_bullet) instead of
// hitting at once. Each tick every bullet flies its step, stops at the first rock pixel on the
// way, and hits the first enemy its path passes close enough to (the enemy grid the agents
// pass filled, plus the boss list). A hit goes in the damage buffer like a turret's (the
// agents pass applies it next tick) and its XP to the turret that fired it. A bullet that
// reaches the end of its flight drops harmlessly. While paused bullets are only drawn.
// Misses chip rock (build order step 4; DESIGN.md "Erosion kept slow"): a bullet that stops
// at stone or ore wears that pixel by MISS_CHIP of its damage (rock.glslinc), so a
// chokepoint's walls wear down only slowly over a long fight and the broken pixel drops a
// pile like any dig. Bedrock, walls and buildings aren't chipped.
// Momentum (user, 2026-12-21): past its gun's reach a bullet slows and weakens (bullet_power in
// common.glslinc), so a stray that flies on hurts and chips less the farther it goes.
// The pixel horde (phase B): with horde on, a bullet also stops at the first pixel on its path
// holding a stack and hits that stack's top enemy (horde_hit.glslinc), if it comes before any
// agent it would hit.
#include "common.glslinc"

layout(local_size_x = 64) in;
layout(set = 0, binding = 0, r32ui) uniform restrict uimage2D world;
layout(set = 0, binding = 2, rgba8) uniform restrict writeonly image2D color_out;

struct Agent {
	vec2 pos;
	vec2 dir;
	float hp;
	uint kind;
	uint seed;
	uint variant;
};
layout(set = 0, binding = 3, std430) restrict readonly buffer Agents {
	Agent agents[];
};
layout(set = 0, binding = 4, std430) restrict buffer Damage {
	uint damage[];
};
layout(set = 0, binding = 5, std430) restrict readonly buffer BinCounts {
	uint bin_counts[];
};
layout(set = 0, binding = 6, std430) restrict readonly buffer BinItems {
	uint bin_items[];
};
// XP per turret slot in hundredths; the turrets pass moves it into the record next tick.
layout(set = 0, binding = 11, std430) restrict buffer XpGain {
	uint xp_gain[];
};
layout(set = 0, binding = 15, std430) restrict readonly buffer Variants {
	uint spawn_counts[VARIANT_SLOTS];
	Variant variants[];
};
// Per-tick counters (see agents.glsl); this pass adds only the rock its misses break.
layout(set = 0, binding = 22, std430) restrict buffer Stats {
	uint stats[];
};
layout(set = 0, binding = 23, std430) restrict buffer AgentStatus {
	uint agent_status[];
};
layout(set = 0, binding = 24, std430) restrict buffer Bullets {
	uint bullet_head;
	uint bullet_pad[3];
	Bullet bullets[];
};

layout(push_constant, std430) uniform Params {
	ivec2 world_size;
	uint bins;
	uint bin_px;
	uint bin_cap;
	uint frame;
	float dt;
	uint frozen; // 1 = the game is paused: only draw.
	uint horde; // 1 = the pixel horde is out: bullets hit its stacks too.
	uint pad0;
	uint pad1;
	uint pad2;
} p;

#include "hit.glslinc"
#include "rock.glslinc"
#include "horde_common.glslinc"
#include "horde_hit.glslinc"

// How close (px) a bullet's path must pass an enemy's center to hit it, on top of half its body.
const float HIT_RADIUS = 0.6;
// Share of a missing bullet's damage (after momentum) that wears the rock it stops at: a
// full-power Riveter miss (1 damage) takes a sixteenth of a stone pixel (4 HP); dirt wears
// twice as fast, ore half, hard rock a third.
const float MISS_CHIP = 0.25;
const vec3 TRACER_HEAD = vec3(1.0, 0.95, 0.65);
const vec3 TRACER_TAIL = vec3(0.75, 0.5, 0.2);

bool inside(ivec2 g) {
	return all(greaterThanEqual(g, ivec2(0))) && all(lessThan(g, p.world_size));
}

void plot(ivec2 q, vec3 col) {
	if (inside(q)) {
		imageStore(color_out, q, vec4(col, TAG_GLOW));
	}
}

float body_reach(Agent a) {
	return 0.5 * float(body_size(variants[a.variant]));
}

// How far along [param from]..[param to] (0..1) the path first passes agent [param ai] close
// enough to hit it, or 2.0 when it doesn't.
float hit_along(uint ai, vec2 from, vec2 to) {
	Agent a = agents[ai];
	if (a.hp <= 0.0) {
		return 2.0;
	}
	vec2 ab = to - from;
	float t = clamp(dot(a.pos - from, ab) / max(dot(ab, ab), 1e-5), 0.0, 1.0);
	return distance(a.pos, from + ab * t) < HIT_RADIUS + body_reach(a) ? t : 2.0;
}

void main() {
	uint i = gl_GlobalInvocationID.x;
	if (i >= BULLET_SLOTS) {
		return;
	}
	Bullet b = bullets[i];
	if (b.life == 0u) {
		return;
	}
	if (p.frozen != 0u) {
		plot(ivec2(b.pos), TRACER_HEAD);
		return;
	}
	// Momentum: speed falls with power to a third, damage to nothing.
	float power = bullet_power(b.life, p.dt);
	float damage = b.damage * power;
	vec2 from = b.pos;
	vec2 to = from + b.vel * p.dt * (0.35 + 0.65 * power);
	// Rock (or the map edge) on the way: the path ends at the first solid pixel.
	float stop = 1.0;
	bool hit_rock = false;
	ivec2 rock_at = ivec2(0);
	uint rock_cell_value = 0u;
	// The first horde stack on the way (before any rock): where along the path, and the pixel.
	float horde_t = 2.0;
	ivec2 horde_at = ivec2(0);
	uint horde_layer = HL_GROUND;
	int steps = int(ceil(distance(from, to)));
	for (int s = 1; s <= steps; s++) {
		float t = float(s) / float(steps);
		ivec2 g = ivec2(mix(from, to, t));
		if (!inside(g)) {
			stop = t;
			hit_rock = true;
			break;
		}
		uint c = imageLoad(world, g).r;
		if (is_solid(mat_of(c))) {
			stop = t;
			hit_rock = true;
			rock_at = g;
			rock_cell_value = c;
			break;
		}
		if (p.horde != 0u && horde_t > 1.0) {
			// A stack on the path's pixel or beside it (about the agents' HIT_RADIUS plus a
			// pixel body): a lone pixel moves while the bullet flies, so an exact hit is rare.
			// Ground stacks first, then flyers (only the Riveter fires bullets, and it reaches both).
			const ivec2 NEAR[5] = ivec2[5](ivec2(0), ivec2(1, 0), ivec2(0, 1), ivec2(-1, 0), ivec2(0, -1));
			for (uint l = HL_GROUND; l <= HL_AIR && horde_t > 1.0; l++) {
				for (int n = 0; n < 5 && horde_t > 1.0; n++) {
					ivec2 q = g + NEAR[n];
					if (inside(q) && count_of(horde_cell_at(q, l)) > 0u) {
						horde_t = t;
						horde_at = q;
						horde_layer = l;
					}
				}
			}
		}
	}
	to = mix(from, to, stop);
	horde_t = horde_t <= 1.0 ? horde_t / max(stop, 1e-5) : 2.0; // Along the shortened path.
	// The first enemy along the path: the bins the path's box touches, then the bosses.
	uint best = 0xFFFFFFFFu;
	float best_t = 2.0;
	int bin_px = int(p.bin_px);
	float pad = HIT_RADIUS + 1.0;
	ivec2 lo = clamp(ivec2(min(from, to) - pad) / bin_px, ivec2(0), ivec2(int(p.bins) - 1));
	ivec2 hi = clamp(ivec2(max(from, to) + pad) / bin_px, ivec2(0), ivec2(int(p.bins) - 1));
	for (int by = lo.y; by <= hi.y; by++) {
		for (int bx = lo.x; bx <= hi.x; bx++) {
			uint bin = uint(by) * p.bins + uint(bx);
			uint n = min(bin_counts[bin], p.bin_cap);
			for (uint k = 0u; k < n; k++) {
				uint ai = bin_items[bin * p.bin_cap + k];
				float t = hit_along(ai, from, to);
				if (t < best_t) {
					best_t = t;
					best = ai;
				}
			}
		}
	}
	uint bosses = min(bin_counts[p.bins * p.bins], BOSS_SLOTS);
	for (uint k = 0u; k < bosses; k++) {
		uint ai = bin_counts[p.bins * p.bins + 1u + k];
		float t = hit_along(ai, from, to);
		if (t < best_t) {
			best_t = t;
			best = ai;
		}
	}
	if (horde_t <= 1.0 && horde_t < best_t) {
		shot_element = b.element;
		float xp = horde_hit(horde_at, horde_layer, damage, DT_BLUDGEON, false);
		atomicAdd(xp_gain[b.owner], uint(xp * 100.0));
		plot(horde_at, vec3(1.0)); // Spark where it hit.
		b.life = 0u;
	} else if (best != 0xFFFFFFFFu) {
		shot_element = b.element;
		float xp = hit(best, damage, DT_BLUDGEON, agents[best].hp);
		atomicAdd(xp_gain[b.owner], uint(xp * 100.0));
		plot(ivec2(mix(from, to, best_t)), vec3(1.0)); // Spark where it hit.
		b.life = 0u;
	} else if (hit_rock) {
		if (rock_cell_value != 0u) {
			wear_rock(rock_at, rock_cell_value, damage * MISS_CHIP);
		}
		plot(ivec2(to), TRACER_TAIL); // Spark on the rock face.
		b.life = 0u;
	} else {
		b.pos = to;
		b.life -= 1u;
		// A two-pixel tracer: bright head, dim tail, both fading as the bullet spends itself.
		float glow = 0.45 + 0.55 * power;
		plot(ivec2(to - normalize(b.vel) * 1.5), TRACER_TAIL * glow);
		plot(ivec2(to), TRACER_HEAD * glow);
	}
	bullets[i] = b;
}
