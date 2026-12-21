#[compute]
#version 450
// The pixel horde (docs/pixel_horde_plan.md, phase A): every world pixel holds a stack of
// 0..max_stack enemies of one kind and tier, like a rubble pile. Stacks flow toward the core
// down the game's flow field, pile up where they are blocked, bite buildings in their way and
// hit the core. Moves are resolved in three passes so no enemy is lost or doubled when several
// pixels want the same target: PROPOSE (each stack picks a neighbor and an amount), ACCEPT
// (each pixel takes what fits, same kind and tier only), APPLY (both sides apply the accepted
// moves; the core takes what reaches it). SPAWN adds enemies in a disk before the moves;
// RENDER draws the stacks over the world colors. One shader, a pass per mode (HordeLayer).
#include "common.glslinc"
#include "turret_common.glslinc"

layout(local_size_x = 8, local_size_y = 8) in;

const uint MODE_SPAWN = 0u;
const uint MODE_PROPOSE = 1u;
const uint MODE_ACCEPT = 2u;
const uint MODE_APPLY = 3u;
const uint MODE_RENDER = 4u;

// Horde kinds (bits 8-11 of a cell): plain now, element kinds in phase E.
const uint HK_PLAIN = 0u;

// Eight neighbors round the circle: the opposite of d is (d + 4) & 7.
const ivec2 DIRS[8] = ivec2[8](ivec2(1, 0), ivec2(1, 1), ivec2(0, 1), ivec2(-1, 1),
		ivec2(-1, 0), ivec2(-1, -1), ivec2(0, -1), ivec2(1, -1));

layout(set = 0, binding = 0, r32ui) uniform restrict readonly uimage2D world;
layout(set = 0, binding = 1, r32f) uniform restrict readonly image2D dist;
layout(set = 0, binding = 2, rgba8) uniform restrict writeonly image2D color_out;
layout(set = 0, binding = 3, rg32f) uniform restrict readonly image2D height;
// Fog of war: bit 0 ground visible. Stacks out of sight aren't drawn.
layout(set = 0, binding = 4, r32ui) uniform restrict readonly uimage2D vis;
// Building footprints (slot + 1 per pixel, occupancy.glsl), their records (wrecked ones don't
// block) and the damage enemies bite into them (thousandths of HP).
layout(set = 0, binding = 5, r32ui) uniform restrict readonly uimage2D occupancy;
layout(set = 0, binding = 6, std430) restrict readonly buffer Turrets { Turret turrets[]; };
layout(set = 0, binding = 7, std430) restrict buffer BuildingDamage { int building_damage[]; };
// The world's per-tick counters (agents.glsl): stats[0] is core damage.
layout(set = 0, binding = 8, std430) restrict buffer WorldStats { uint stats[]; };
// A pixel's stack: count bits 0-7, kind 8-11, tier 12-15, wound 16-31 (damage the top enemy
// has taken, as a share of its HP in 1/65536 steps; phase B).
layout(set = 0, binding = 9, std430) restrict buffer Cells { uint cells[]; };
// A stack's move this tick: INTENT_VALID | tier << 15 | kind << 11 | amount << 3 | direction.
layout(set = 0, binding = 10, std430) restrict buffer Intent { uint intent[]; };
// Which neighbors' moves a pixel accepted: bit d = the neighbor at DIRS[d].
layout(set = 0, binding = 11, std430) restrict buffer Accepted { uint accepted[]; };
// The horde's counters this tick: 0 alive, 1 enemies that reached the core, 2 spawned,
// 3 killed (phase B).
layout(set = 0, binding = 12, std430) restrict buffer HordeStats { uint horde_stats[]; };

layout(push_constant, std430) uniform Params {
	ivec2 world_size;
	ivec2 flow_size;

	uint cell_px;
	uint mode;
	uint frame;
	float dt;

	uint max_stack;
	float move_chance; // Chance per tick a full stack moves (a lone enemy 60% of this).
	float move_share; // Share of a stack that goes when it moves (at least one).
	float crowd; // Pull toward emptier pixels: flow pixels per full stack of difference.

	float jitter; // Random wander added to each move choice, in flow pixels.
	uint buildings_block; // 1 = buildings block the horde, which bites them (0 in the perf scene).
	float bite; // Damage per second one enemy does to a building it presses on.
	uint core_damage; // Core damage per enemy that reaches it.

	vec2 spawn_at; // SPAWN: the disk's center, radius and how many enemies it holds.
	float spawn_radius;
	uint spawn_count;
} p;

const uint INTENT_VALID = 0x80000000u;

shared uint s_alive[64];
shared uint s_core[64];

// --- Cells ---------------------------------------------------------------------

uint count_of(uint cell) { return cell & 0xFFu; }
uint hkind_of(uint cell) { return (cell >> 8u) & 0xFu; }
uint tier_of(uint cell) { return (cell >> 12u) & 0xFu; }
uint wound_of(uint cell) { return cell >> 16u; }
// Kind and tier together: only stacks with the same group merge.
uint group_of(uint cell) { return (cell >> 8u) & 0xFFu; }
uint make_stack(uint count, uint group, uint wound) {
	return count == 0u ? 0u : (min(count, 255u) | (group << 8u) | (wound << 16u));
}

uint rand_u(ivec2 c, uint salt) {
	return hash3(uint(c.x) + uint(c.y) * 65536u, p.frame * 16u + salt, 0x9e3779b9u);
}
float rand_at(ivec2 c, uint salt) { return rand01(rand_u(c, salt)); }

// Whole enemies from an expected amount: the fraction becomes a chance of one more.
uint stochastic(float amount, ivec2 c, uint salt) {
	float whole = floor(amount);
	return uint(whole) + (rand_at(c, salt) < amount - whole ? 1u : 0u);
}

// --- The ground ----------------------------------------------------------------

int idx(ivec2 c) { return c.y * p.world_size.x + c.x; }
bool in_map(ivec2 c) { return all(greaterThanEqual(c, ivec2(0))) && all(lessThan(c, p.world_size)); }
uint mat_at(ivec2 c) { return mat_of(imageLoad(world, c).r); }
bool is_core(ivec2 c) { return in_map(c) && mat_at(c) == M_CORE; }

// The standing building (slot + 1) on pixel c; 0 = none (or buildings don't block).
uint building_on(ivec2 c) {
	if (p.buildings_block == 0u) {
		return 0u;
	}
	uint s = imageLoad(occupancy, c).r;
	return (s == 0u || is_wrecked(turrets[s - 1u])) ? 0u : s;
}

// Ground the horde can stand on: no rock, wall or core, no standing building.
bool walkable(ivec2 c) {
	return in_map(c) && !is_solid(mat_at(c)) && building_on(c) == 0u;
}

bool cliff_between(ivec2 a, ivec2 b) {
	return abs(imageLoad(height, b).r - imageLoad(height, a).r) > CLIFF_STEP;
}

// Distance to the core at pixel c, in pixels: the flow field (one cell per cell_px pixels)
// sampled bilinearly from the open cells round it, so pixels inside one cell still spread out.
float pixel_dist(ivec2 c) {
	vec2 f = (vec2(c) + 0.5) / float(p.cell_px) - 0.5;
	ivec2 f0 = ivec2(floor(f));
	vec2 t = f - vec2(f0);
	float sum = 0.0;
	float weight = 0.0;
	for (int k = 0; k < 4; k++) {
		ivec2 o = ivec2(k & 1, k >> 1);
		ivec2 g = f0 + o;
		if (any(lessThan(g, ivec2(0))) || any(greaterThanEqual(g, p.flow_size))) {
			continue;
		}
		float d = imageLoad(dist, g).r;
		float w = (o.x == 1 ? t.x : 1.0 - t.x) * (o.y == 1 ? t.y : 1.0 - t.y);
		if (d < INF_DIST * 0.5 && w > 0.0) {
			sum += d * w;
			weight += w;
		}
	}
	return weight > 1e-4 ? sum / weight * float(p.cell_px) : INF_DIST;
}

// --- Passes --------------------------------------------------------------------

// Adds enemies in a disk round spawn_at: each open pixel takes its share of spawn_count (the
// fraction by chance), up to the cap; a pixel holding another group is skipped.
void spawn(ivec2 c) {
	if (!walkable(c) || distance(vec2(c) + 0.5, p.spawn_at) > p.spawn_radius) {
		return;
	}
	float area = max(3.14159 * p.spawn_radius * p.spawn_radius, 1.0);
	uint add = stochastic(float(p.spawn_count) / area, c, 1u);
	int i = idx(c);
	uint cell = cells[i];
	uint n = count_of(cell);
	if (add == 0u || (n > 0u && group_of(cell) != HK_PLAIN)) {
		return;
	}
	add = min(add, p.max_stack - min(n, p.max_stack));
	if (add == 0u) {
		return;
	}
	cells[i] = make_stack(n + add, HK_PLAIN, wound_of(cell));
	atomicAdd(horde_stats[2], add);
}

// Each stack picks one neighbor to send part of itself to: down the flow field, toward emptier
// pixels, with jitter so the horde seethes instead of marching in lines. A stack whose way
// down is a building presses on it and bites it instead of moving.
void propose(ivec2 c) {
	int i = idx(c);
	intent[i] = 0u;
	uint cell = cells[i];
	uint n = count_of(cell);
	if (n == 0u) {
		return;
	}
	float fullness = float(n) / float(p.max_stack);
	float chance = p.move_chance * (0.6 + 0.4 * fullness);
	if (is_liquid(mat_at(c))) {
		chance *= 0.5; // Wading.
	}
	if (rand_at(c, 2u) >= chance) {
		return;
	}
	float here = pixel_dist(c);
	// Stranded (no field here): any neighbor with a way on beats staying.
	float base = here < INF_DIST * 0.5 ? here : 1.0e8;
	uint group = group_of(cell);
	int best = -1;
	float best_score = 0.0;
	uint best_room = 0u;
	int press = -1; // A building neighbor further down than any open move.
	float press_score = 0.0;
	for (int d = 0; d < 8; d++) {
		ivec2 nb = c + DIRS[d];
		if (!in_map(nb) || cliff_between(c, nb)) {
			continue;
		}
		// No squeezing diagonally between two blocked corners.
		if ((d & 1) == 1 && !walkable(c + ivec2(DIRS[d].x, 0)) && !walkable(c + ivec2(0, DIRS[d].y))
				&& !is_core(c + ivec2(DIRS[d].x, 0)) && !is_core(c + ivec2(0, DIRS[d].y))) {
			continue;
		}
		float step_len = (d & 1) == 1 ? 1.41421 : 1.0;
		if (is_core(nb)) {
			best = d;
			best_score = -1.0e9;
			best_room = 255u;
			continue;
		}
		float nd = pixel_dist(nb);
		if (nd >= INF_DIST * 0.5) {
			continue;
		}
		float slope = (nd - base) / step_len;
		if (!walkable(nb)) {
			if (building_on(nb) != 0u && slope < press_score) {
				press = d;
				press_score = slope;
			}
			continue;
		}
		uint other = cells[idx(nb)];
		uint other_n = count_of(other);
		if (other_n > 0u && group_of(other) != group) {
			continue;
		}
		uint room = p.max_stack - min(other_n, p.max_stack);
		if (room == 0u) {
			continue;
		}
		float score = slope + p.crowd * (float(other_n) - float(n)) / float(p.max_stack);
		score -= p.jitter * rand_at(c, 3u + uint(d));
		if (score < best_score) {
			best_score = score;
			best = d;
			best_room = room;
		}
	}
	if (press >= 0 && (best < 0 || press_score < best_score - p.jitter)) {
		// Pressing on a building: every enemy in the stack bites it.
		uint s = building_on(c + DIRS[press]);
		atomicAdd(building_damage[s - 1u], int(p.bite * p.dt * 1000.0 * float(n)));
		return;
	}
	if (best < 0) {
		return;
	}
	// Movers leave the wounded top enemy behind, so a move never splits a wound.
	uint movable = wound_of(cell) > 0u ? n - 1u : n;
	uint amount = min(min(uint(ceil(float(n) * p.move_share)), movable), best_room);
	if (amount == 0u) {
		return;
	}
	intent[i] = INTENT_VALID | (group << 11u) | (amount << 3u) | uint(best);
}

// Each pixel takes the moves aimed at it, in a random order each tick, while they fit: an
// empty pixel takes the first group that arrives, then only that group, up to max_stack.
// The core takes everything.
void accept(ivec2 c) {
	int i = idx(c);
	accepted[i] = 0u;
	bool core_cell = is_core(c);
	if (!core_cell && !walkable(c)) {
		return;
	}
	uint cell = cells[i];
	uint taken = count_of(cell);
	uint group = group_of(cell);
	bool has_group = taken > 0u;
	uint start = rand_u(c, 4u) & 7u;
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
		if (core_cell) {
			mask |= 1u << d;
			continue;
		}
		uint amount = (it >> 3u) & 0xFFu;
		uint their_group = (it >> 11u) & 0xFFu;
		if (!has_group) {
			group = their_group;
			has_group = true;
		}
		if (their_group != group || taken + amount > p.max_stack) {
			continue;
		}
		taken += amount;
		mask |= 1u << d;
	}
	accepted[i] = mask;
}

// Applies the accepted moves on both sides; enemies that stepped into the core hit it.
void apply(ivec2 c, bool inside) {
	uint alive = 0u;
	uint reached = 0u;
	if (inside) {
		int i = idx(c);
		uint cell = cells[i];
		uint n = count_of(cell);
		uint group = group_of(cell);
		uint wound = wound_of(cell);
		uint it = intent[i];
		if ((it & INTENT_VALID) != 0u) {
			uint dir = it & 7u;
			ivec2 target = c + DIRS[dir];
			if ((accepted[idx(target)] & (1u << ((dir + 4u) & 7u))) != 0u) {
				n -= (it >> 3u) & 0xFFu;
			}
		}
		uint arrived = 0u;
		uint mask = accepted[i];
		for (uint d = 0u; d < 8u; d++) {
			if ((mask & (1u << d)) != 0u) {
				uint their = intent[idx(c + DIRS[d])];
				arrived += (their >> 3u) & 0xFFu;
				group = (their >> 11u) & 0xFFu;
			}
		}
		if (is_core(c)) {
			reached = arrived + n;
			n = 0u;
		} else {
			if (count_of(cell) == 0u) {
				wound = 0u; // Arrivals on empty ground are unhurt (movers never carry a wound).
			} else {
				group = group_of(cell);
			}
			n += arrived;
		}
		cells[i] = make_stack(n, group, wound);
		alive = n;
	}
	uint lane = gl_LocalInvocationIndex;
	s_alive[lane] = alive;
	s_core[lane] = reached;
	barrier();
	if (lane == 0u) {
		uint a = 0u;
		uint e = 0u;
		for (int k = 0; k < 64; k++) {
			a += s_alive[k];
			e += s_core[k];
		}
		if (a > 0u) {
			atomicAdd(horde_stats[0], a);
		}
		if (e > 0u) {
			atomicAdd(horde_stats[1], e);
			atomicAdd(stats[0], e * p.core_damage);
		}
	}
}

// Brightness by count on a log scale (one enemy, eight and a full stack all look different),
// with a faint shimmer so a still crowd stays alive; hidden under fog.
vec3 kind_color(uint kind) {
	return vec3(0.86, 0.84, 0.8);
}

void render(ivec2 c) {
	uint cell = cells[idx(c)];
	uint n = count_of(cell);
	if (n == 0u || (imageLoad(vis, c).r & 1u) == 0u) {
		return;
	}
	float level = log2(1.0 + float(n)) / log2(1.0 + float(p.max_stack));
	float shimmer = 0.9 + 0.2 * rand_at(c, 20u);
	vec3 color = kind_color(hkind_of(cell)) * (0.35 + 0.65 * level) * shimmer;
	imageStore(color_out, c, vec4(color, TAG_UNIT));
}

void main() {
	ivec2 c = ivec2(gl_GlobalInvocationID.xy);
	if (p.mode == MODE_APPLY) {
		// Every thread reaches the barrier inside apply, so no early return here.
		apply(c, in_map(c));
		return;
	}
	if (p.mode == MODE_SPAWN) {
		// Dispatched over the disk's bounding box only.
		c += ivec2(floor(p.spawn_at - p.spawn_radius));
	}
	if (!in_map(c)) {
		return;
	}
	if (p.mode == MODE_SPAWN) {
		spawn(c);
	} else if (p.mode == MODE_PROPOSE) {
		propose(c);
	} else if (p.mode == MODE_ACCEPT) {
		accept(c);
	} else if (p.mode == MODE_RENDER) {
		render(c);
	}
}
