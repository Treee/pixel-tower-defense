#[compute]
#version 450
// The pixel horde (docs/pixel_horde_plan.md, phases A-B): every world pixel holds a stack of
// 0..max_stack enemies of one kind and tier, like a rubble pile. Stacks flow toward the core
// down the game's flow field, pile up where they are blocked, bite buildings in their way and
// hit the core. Moves are resolved in three passes so no enemy is lost or doubled when several
// pixels want the same target: PROPOSE (each stack picks a neighbor and an amount), ACCEPT
// (each pixel takes what fits, same kind and tier only), APPLY (both sides apply the accepted
// moves; the core takes what reaches it). SPAWN adds enemies in a disk before the moves;
// RENDER draws the stacks over the world colors. One shader, a pass per mode (HordeLayer).
// DAMAGE (phase B) runs first each tick: the hits turrets and bullets put in the damage buffer
// last tick, plus blast, fire and poison on the ground, become kills (the top enemy's wound
// carries over, so one big hit kills several); kills drop their rubble straight into the ground.
// APPLY also fills the targeting bins turrets aim with (horde_common.glslinc).
// Phase C: statuses and pushes live on the ground (horde_common.glslinc). DAMAGE ticks their
// timers down, wets stacks standing in water and deals burning and poison to every enemy on the
// pixel; PROPOSE holds frozen stacks still, slows chilled ones and moves pushed ones along the
// push (a Charge's shockwave: most of the stack, every tick; the Sprayer's water: a share).
// Phase E: element kinds (fire, frost, electric, acid walkers; kind = element id) with their own
// caps and colors from the kind table. A kill sets off its element's death effect by chance
// (element_effects.glslinc: fire ground, acid pool, EMP), more often from a fuller stack, so a
// dense element stream stays dangerous without covering the whole chokepoint; frost stacks chill
// the buildings round them while they live. Diggers (HK_DIGGER) follow their own field (dig_dist),
// where rock and buildings cost little more than open ground, so they head roughly straight for
// the core and dig through what is in their way: a stack wears the rock face ahead of it by
// DIG_DPS per digger (rock.glslinc, quiet), chews walls and bites buildings, so a fuller stack digs
// faster (user, 2026-12-21: slow, and diggers piling up speed it up).
// Flyers (HK_FLYER) live in the air layer: they follow the flyers' field (fly_dist,
// only rock blocks it), cross walls, buildings, water and cliffs, take no ground damage but blasts,
// and buzz like hornets: every tick, half the stack at once, a wide random wander and a pull toward
// fuller pixels so they clump into flocks (user, 2026-12-21). They never bite: they want the core.
// Layers (user, 2026-12-21; HL_* in horde_common.glslinc): the cells hold a ground, an air and an
// underground slice, so flyers pass over walkers. The simulation passes run once per layer
// (gl_GlobalInvocationID.z); stacks only meet stacks of their own layer. Diggers spawn underground
// and tunnel hidden down the diggers' field through anything but bedrock, out of every turret's
// reach; near a standing building or the core they SURFACE onto the ground (breaking the rock there
// quietly) and dig on as ground diggers. RENDER draws all layers in one go, the air on top, and
// shows a hidden stack only as a bulge in the seen ground over it (bulge_at).
#include "common.glslinc"
#include "turret_common.glslinc"
#include "horde_common.glslinc"

layout(local_size_x = 8, local_size_y = 8) in;

const uint MODE_SPAWN = 0u;
const uint MODE_PROPOSE = 1u;
const uint MODE_ACCEPT = 2u;
const uint MODE_APPLY = 3u;
const uint MODE_RENDER = 4u;
const uint MODE_DAMAGE = 5u;
const uint MODE_SPAWN_AREA = 6u;
const uint MODE_SURFACE = 7u;
// Spawn rings this tick each count their open pixels into horde_stats[SPAWN_AREA_BASE + slot].
const uint SPAWN_AREA_BASE = 4u;

// Eight neighbors round the circle: the opposite of d is (d + 4) & 7.
const ivec2 DIRS[8] = ivec2[8](ivec2(1, 0), ivec2(1, 1), ivec2(0, 1), ivec2(-1, 1),
		ivec2(-1, 0), ivec2(-1, -1), ivec2(0, -1), ivec2(1, -1));

// The ground: read for moves, written by DAMAGE (kills drop their rubble as piles).
layout(set = 0, binding = 0, r32ui) uniform restrict uimage2D world;
layout(set = 0, binding = 1, r32f) uniform restrict readonly image2D dist;
layout(set = 0, binding = 2, rgba8) uniform restrict image2D color_out; // Read too: the bulge shades the ground.
layout(set = 0, binding = 3, rg32f) uniform restrict readonly image2D height;
// Fog of war: bit 0 ground visible. Stacks out of sight aren't drawn.
layout(set = 0, binding = 4, r32ui) uniform restrict readonly uimage2D vis;
// Building footprints (slot + 1 per pixel, occupancy.glsl), their records (wrecked ones don't
// block) and the damage enemies bite into them (thousandths of HP).
layout(set = 0, binding = 5, r32ui) uniform restrict readonly uimage2D occupancy;
layout(set = 0, binding = 6, std430) restrict readonly buffer Turrets { Turret turrets[]; };
layout(set = 0, binding = 7, std430) restrict buffer BuildingDamage { int building_damage[]; };
// The world's per-tick counters (agents.glsl): stats[0] core damage, stats[1] kills, and the
// activity heat cells (HEAT_BASE).
layout(set = 0, binding = 8, std430) restrict buffer WorldStats { uint stats[]; };
// A pixel's stack in each layer (horde_common.glslinc; indexed by cidx).
layout(set = 0, binding = 9, std430) restrict buffer Cells { uint cells[]; };
// A stack's move this tick: INTENT_VALID | tier << 15 | kind << 11 | amount << 3 | direction.
layout(set = 0, binding = 10, std430) restrict buffer Intent { uint intent[]; };
// Which neighbors' moves a pixel accepted: bit d = the neighbor at DIRS[d].
layout(set = 0, binding = 11, std430) restrict buffer Accepted { uint accepted[]; };
// The horde's counters this tick: 0 alive, 1 enemies that reached the core, 2 spawned,
// 3 killed; then each spawn ring's open pixels this tick (SPAWN_AREA_BASE + its slot).
layout(set = 0, binding = 12, std430) restrict buffer HordeStats { uint horde_stats[]; };
// Damage to each pixel's stack since the last DAMAGE pass, thousandths of HP (horde_hit.glslinc).
layout(set = 0, binding = 13, std430) restrict buffer HordeDamage { uint horde_damage[]; };
// The kind table (HordeKind, horde_common.glslinc).
layout(set = 0, binding = 14, std430) restrict readonly buffer HordeKinds { HordeKind horde_kinds[]; };
// Targeting bins (horde_common.glslinc), cleared before each tick and filled by APPLY.
layout(set = 0, binding = 15, std430) restrict buffer HordeBins { uint horde_bins[]; };
// Recent Charge blasts (turrets.glsl): blast and fire damage to stacks earns that turret XP.
layout(set = 0, binding = 16, std430) restrict readonly buffer Blasts {
	uint blast_head;
	uint blast_pad[7];
	Blast blasts[];
};
// XP per turret slot in hundredths; the turrets pass moves it into the record.
layout(set = 0, binding = 17, std430) restrict buffer XpGain { uint xp_gain[]; };
// Ground statuses and pushes, HORDE_STATUS_WORDS per pixel (horde_common.glslinc); turrets and
// bullets raise them (horde_hit.glslinc).
layout(set = 0, binding = 18, std430) restrict buffer HordeStatus { uint horde_status[]; };
// Chill and EMP frames per building (STATUS_CHILL in common.glslinc): frost stacks and electric
// kills mark them (element_effects.glslinc).
layout(set = 0, binding = 19, std430) restrict buffer BuildingStatus { uint building_status[]; };
// The diggers' distance field (flow_cost.glsl dig_cost_out, relaxed like the others).
layout(set = 0, binding = 20, r32f) uniform restrict readonly image2D dig_dist;
// The flyers' distance field (flow_cost.glsl fly_cost_out: open everywhere but rock).
layout(set = 0, binding = 21, r32f) uniform restrict readonly image2D fly_dist;

layout(push_constant, std430) uniform Params {
	ivec2 world_size;
	ivec2 flow_size;

	uint cell_px;
	uint mode;
	uint frame;
	float dt;

	uint max_stack; // The plain kind's cap (debug knob); a kind's own cap applies below it.
	float move_chance; // Chance per tick a full stack moves (a lone enemy 60% of this).
	float move_share; // Share of a stack that goes when it moves (at least one).
	float crowd; // Pull toward emptier pixels: flow pixels per full stack of difference.

	float jitter; // Random wander added to each move choice, in flow pixels.
	uint buildings_block; // 1 = buildings block the horde, which bites them (0 in the perf scene).
	float salvage_scale; // Debris efficiency: rubble per kill is the kind's worth times this.
	float ore_drop_scale; // Multiplies the kind's ore drop chance.

	vec2 spawn_at; // SPAWN, SPAWN_AREA: the ring's center, outer radius and how many enemies it holds.
	float spawn_radius;
	uint spawn_count;

	uint look; // RENDER: 0 smooth (brightness by count), 1 textured (bodies jostling).
	float spawn_inner; // SPAWN, SPAWN_AREA: the ring's inner radius (0 = a full disk; a nest's body).
	uint spawn_slot; // SPAWN, SPAWN_AREA: this tick's ring number (its open pixel counter).
	uint spawn_kind; // SPAWN, SPAWN_AREA: the ring's horde kind (HordeLayer.KIND_*).
} p;

const uint INTENT_VALID = 0x80000000u;

shared uint s_alive[64];
shared uint s_core[64];
shared uint s_core_damage[64];
shared uint s_front;

// Damage per second an enemy takes standing in a blast, in fire (times the kind's fire factor)
// and in poison gas: as for the agents (agents.glsl).
const float BLAST_DPS = 20.0;
const float FIRE_DPS = 2.0;
const float LAVA_DPS = 4.0; // Standing in lava, times the kind's fire factor.
// On ice a stack picks its step sloppily: this many times the usual jitter (phase 3).
const float ICE_SLIP = 4.0;
const float POISON_DPS = 0.8;
// Ground statuses, as for the agents (agents.glsl): burning (away from fire, times the fire
// factor) and poisoned take HP each tick, chilled stacks move CHILL_SPEED as often; standing in
// water wets for WATER_WET_SECONDS.
const float BURN_DPS = 1.0;
const float POISONED_DPS = 0.6;
const float CHILL_SPEED = 0.5;
const float WATER_WET_SECONDS = 1.0;
// Pushes: the share of a stack a shockwave moves each tick, and the share the Sprayer's water
// moves with the chance it does so on a tick (about 4 px/s back against a walk of about 7 px/s
// forward on the other ticks: a sprayed stream nearly halts, as sprayed agents do).
const float SHOCK_SHARE = 0.8;
const float SPRAY_SHARE = 0.25;
const float SPRAY_PUSH_CHANCE = 0.25;
// Element death effects (user, 2026-12-21: by chance): the chance one kill sets off its effect,
// from DEATH_EFFECT_CHANCE for a lone enemy to twice that for a full stack. A pixel sets off at
// most one effect a tick however many die on it.
const float DEATH_EFFECT_CHANCE = 0.1;

// Diggers: rock HP one digger wears off the face ahead of it per second while its stack acts
// (stacks act on about 60% of ticks: ~0.6 HP/s, a stone pixel in ~7 s alone, under 0.5 s for a full
// stack of 16), and how much rock HP a player's wall pixel counts as.
const float DIG_DPS = 1.0;
const float WALL_DIG_HP = 6.0;

// Flyers: they act on FLY_MOVE_CHANCE of ticks (about 20 px/s at the front, three times a walking
// stream; agent flyers fly 32 px/s), send FLY_SHARE of the stack when they move, wander by FLY_BUZZ
// flow pixels (walkers: p.jitter) and are pulled toward fuller neighbors by FLY_FLOCK times the
// square root of the neighbor's fullness, so even a few flyers clump (walkers are pushed away from
// crowds instead).
const float FLY_MOVE_CHANCE = 0.4;
const float FLY_SHARE = 0.5;
const float FLY_BUZZ = 1.4;
const float FLY_FLOCK = 1.2;

// Hidden diggers: the chance an underground stack moves on a tick (user, 2026-12-21: slow, so the
// bulge over them can be seen coming; was 0.3), and when it surfaces: within SURFACE_REACH px of
// a standing building, or SURFACE_CORE px of the core along the diggers' field.
const float UNDER_MOVE_CHANCE = 0.1;
const float SURFACE_REACH = 9.0;
const float SURFACE_CORE = 24.0;

// Which field a stack follows (field_dist).
const uint FIELD_WALK = 0u;
const uint FIELD_DIG = 1u;
const uint FIELD_FLY = 2u;

#include "element_effects.glslinc"
#include "rock.glslinc"

// --- Cells (layout in horde_common.glslinc) -------------------------------------

HordeKind kind_of(uint cell) { return horde_kinds[min(hkind_of(cell), HORDE_KINDS - 1u)]; }
// The most enemies of [param group] one pixel holds: its kind's cap, at most max_stack.
uint cap_of(uint group) {
	return clamp(horde_kinds[min(group & 0xFu, HORDE_KINDS - 1u)].cap, 1u, max(p.max_stack, 1u));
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

// The layer this invocation works on (main sets it: gl_GlobalInvocationID.z, or the spawn
// ring's kind's layer).
uint L = HL_GROUND;
// Pixel c's index in the map, and its cell's index in layer [param layer] (cells, intent,
// accepted, damage and statuses are all per layer).
int idx(ivec2 c) { return c.y * p.world_size.x + c.x; }
int cidx_in(ivec2 c, uint layer) { return int(layer) * p.world_size.x * p.world_size.y + idx(c); }
int cidx(ivec2 c) { return cidx_in(c, L); }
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

// Air flyers can be in: anything but natural rock (stone, ore, bedrock) and the core itself.
bool air_open(ivec2 c) {
	if (!in_map(c)) {
		return false;
	}
	uint m = mat_at(c);
	return !is_opaque(m) && m != M_CORE;
}

// Underground: everything but bedrock (and the map's edge).
bool under_open(ivec2 c) {
	return in_map(c) && mat_at(c) != M_BEDROCK;
}

// Pixel c is open to stacks in this invocation's layer.
bool open_here(ivec2 c) {
	return L == HL_AIR ? air_open(c) : (L == HL_UNDER ? under_open(c) : walkable(c));
}

bool cliff_between(ivec2 a, ivec2 b) {
	return abs(imageLoad(height, b).r - imageLoad(height, a).r) > CLIFF_STEP;
}

// Distance to the core at pixel c, in pixels: the flow field (one cell per cell_px pixels)
// sampled bilinearly from the open cells round it, so pixels inside one cell still spread out.
// [param field]: FIELD_WALK, FIELD_DIG (the diggers') or FIELD_FLY (the flyers').
float field_dist(ivec2 c, uint field) {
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
		float d = field == FIELD_DIG ? imageLoad(dig_dist, g).r
			: (field == FIELD_FLY ? imageLoad(fly_dist, g).r : imageLoad(dist, g).r);
		float w = (o.x == 1 ? t.x : 1.0 - t.x) * (o.y == 1 ? t.y : 1.0 - t.y);
		if (d < INF_DIST * 0.5 && w > 0.0) {
			sum += d * w;
			weight += w;
		}
	}
	return weight > 1e-4 ? sum / weight * float(p.cell_px) : INF_DIST;
}
float pixel_dist(ivec2 c) { return field_dist(c, FIELD_WALK); }
// The distance a stack in this invocation's layer measures by: flyers by their field, hidden
// diggers by theirs.
float layer_dist(ivec2 c) {
	return field_dist(c, L == HL_AIR ? FIELD_FLY : (L == HL_UNDER ? FIELD_DIG : FIELD_WALK));
}

// --- Passes --------------------------------------------------------------------

// Open ground in the spawn ring round spawn_at (between spawn_inner and spawn_radius), empty or
// holding the ring's own kind.
bool in_spawn_ring(ivec2 c) {
	float d = distance(vec2(c) + 0.5, p.spawn_at);
	uint cell = cells[cidx(c)];
	return d <= p.spawn_radius && d >= p.spawn_inner && open_here(c)
		&& (count_of(cell) == 0u || group_of(cell) == p.spawn_kind);
}

// Counts the ring's open pixels first, so rock in it doesn't swallow enemies (a den's ring is
// often half rock).
void spawn_area(ivec2 c) {
	if (in_spawn_ring(c)) {
		atomicAdd(horde_stats[SPAWN_AREA_BASE + p.spawn_slot], 1u);
	}
}

// Adds enemies in the ring round spawn_at: each open pixel takes its share of spawn_count (the
// fraction by chance), up to the kind's cap; a pixel holding another group is skipped.
void spawn(ivec2 c) {
	if (!in_spawn_ring(c)) {
		return;
	}
	float area = max(float(horde_stats[SPAWN_AREA_BASE + p.spawn_slot]), 1.0);
	uint add = stochastic(float(p.spawn_count) / area, c, 1u);
	int i = cidx(c);
	uint cell = cells[i];
	uint n = count_of(cell);
	if (add == 0u || (n > 0u && group_of(cell) != p.spawn_kind)) {
		return;
	}
	uint cap = cap_of(p.spawn_kind);
	add = min(add, cap - min(n, cap));
	if (add == 0u) {
		return;
	}
	cells[i] = make_stack(n + add, p.spawn_kind, wound_of(cell));
	atomicAdd(horde_stats[2], add);
}

// Room for [param group] on the neighbor at DIRS[d] of c, by a stack's move rules (in the map, no
// cliff, open in this layer, no squeezing between blocked corners, same group or empty; only the
// ground has cliffs); 0 = can't go.
uint room_toward(ivec2 c, int d, uint group) {
	ivec2 nb = c + DIRS[d];
	if (!open_here(nb) || (L == HL_GROUND && cliff_between(c, nb))) {
		return 0u;
	}
	if ((d & 1) == 1 && !open_here(c + ivec2(DIRS[d].x, 0)) && !open_here(c + ivec2(0, DIRS[d].y))) {
		return 0u;
	}
	uint other = cells[cidx(nb)];
	uint other_n = count_of(other);
	if (other_n > 0u && group_of(other) != group) {
		return 0u;
	}
	uint cap = cap_of(group);
	return cap - min(other_n, cap);
}

// A pushed stack moves along the push direction [param dir] (or one of the two next to it, when
// that way is blocked or full), whatever the flow field says: a strong push (shockwave) moves
// SHOCK_SHARE of it every tick, a weak one (the Sprayer) SPRAY_SHARE now and then. Movers leave
// the wounded top behind, as in any move. False when it didn't move.
bool pushed_move(ivec2 c, int i, uint cell, uint dir, bool strong) {
	if (!strong && rand_at(c, 12u) >= SPRAY_PUSH_CHANCE) {
		return false;
	}
	uint n = count_of(cell);
	uint group = group_of(cell);
	int side = rand_at(c, 13u) < 0.5 ? 1 : 7;
	int tries[3] = int[3](int(dir), (int(dir) + side) & 7, (int(dir) + 8 - side) & 7);
	for (int k = 0; k < 3; k++) {
		int d = tries[k];
		uint room = room_toward(c, d, group);
		if (room == 0u) {
			continue;
		}
		uint movable = wound_of(cell) > 0u ? n - 1u : n;
		uint amount = min(min(uint(ceil(float(n) * (strong ? SHOCK_SHARE : SPRAY_SHARE))), movable), room);
		if (amount == 0u) {
			return false;
		}
		intent[i] = INTENT_VALID | (group << 11u) | (amount << 3u) | uint(d);
		return true;
	}
	return false;
}

// Digs into pixel q (a rock face, a wall or a building) with a stack of [param n] diggers: stone
// and ore wear by DIG_DPS each (quietly), a wall breaks by chance, a building is bitten.
void dig_into(ivec2 q, uint n, HordeKind k) {
	uint s = building_on(q);
	if (s != 0u) {
		atomicAdd(building_damage[s - 1u], int(k.bite * p.dt * 1000.0 * float(n)));
		return;
	}
	float amount = DIG_DPS * float(n) * p.dt;
	uint w = imageLoad(world, q).r;
	uint m = mat_of(w);
	if (is_wearable(m)) {
		wear_rock_by(q, w, amount, false);
	} else if (m == M_WALL && rand_at(q, 35u) < amount / WALL_DIG_HP) {
		imageAtomicCompSwap(world, q, w, make_cell(M_RUBBLE, 0u, shade_of(w)));
	}
}

// A digger stack's move: down the diggers' field, where a rock face, wall or building ahead (never
// diagonally, so the tunnel stays passable) counts like open ground. When the best way is through
// one, the stack stays and digs into it; else it moves like any stack.
void propose_digger(ivec2 c, int i, uint cell, uint n, uint cap) {
	float here = field_dist(c, FIELD_DIG);
	float base = here < INF_DIST * 0.5 ? here : 1.0e8;
	uint group = group_of(cell);
	int best = -1;
	float best_score = 0.0;
	uint best_room = 0u;
	bool best_dig = false;
	for (int d = 0; d < 8; d++) {
		ivec2 nb = c + DIRS[d];
		if (!in_map(nb) || cliff_between(c, nb)) {
			continue;
		}
		bool diagonal = (d & 1) == 1;
		if (is_core(nb)) {
			best = d;
			best_score = -1.0e9;
			best_room = 255u;
			best_dig = false;
			continue;
		}
		if (diagonal && !walkable(c + ivec2(DIRS[d].x, 0)) && !walkable(c + ivec2(0, DIRS[d].y))) {
			continue;
		}
		float nd = field_dist(nb, FIELD_DIG);
		if (nd >= INF_DIST * 0.5) {
			continue;
		}
		float score = (nd - base) / (diagonal ? 1.41421 : 1.0) - p.jitter * rand_at(c, 3u + uint(d));
		if (!walkable(nb)) {
			uint m = mat_at(nb);
			bool diggable = building_on(nb) != 0u || is_wearable(m) || m == M_WALL;
			if (!diagonal && diggable && score < best_score) {
				best = d;
				best_score = score;
				best_dig = true;
			}
			continue;
		}
		uint other = cells[cidx(nb)];
		uint other_n = count_of(other);
		if (other_n > 0u && group_of(other) != group) {
			continue;
		}
		uint room = cap - min(other_n, cap);
		if (room == 0u) {
			continue;
		}
		score += p.crowd * (float(other_n) - float(n)) / float(cap);
		if (score < best_score) {
			best = d;
			best_score = score;
			best_room = room;
			best_dig = false;
		}
	}
	if (best < 0) {
		return;
	}
	if (best_dig) {
		dig_into(c + DIRS[best], n, kind_of(cell));
		return;
	}
	uint movable = wound_of(cell) > 0u ? n - 1u : n;
	uint amount = min(min(uint(ceil(float(n) * p.move_share)), movable), best_room);
	if (amount > 0u) {
		intent[i] = INTENT_VALID | (group << 11u) | (amount << 3u) | uint(best);
	}
}

// A flyer stack's move: down the flyers' field over walls, buildings, water and cliffs, with a wide
// buzz and a pull toward fuller neighbors (flocks). Half the stack goes, so a flock keeps together.
void propose_flyer(ivec2 c, int i, uint cell, uint n, uint cap) {
	float here = field_dist(c, FIELD_FLY);
	float base = here < INF_DIST * 0.5 ? here : 1.0e8;
	uint group = group_of(cell);
	int best = -1;
	float best_score = 1.0e9;
	uint best_room = 0u;
	for (int d = 0; d < 8; d++) {
		ivec2 nb = c + DIRS[d];
		if (is_core(nb)) {
			best = d;
			best_score = -1.0e9;
			best_room = 255u;
			continue;
		}
		uint room = room_toward(c, d, group);
		if (room == 0u) {
			continue;
		}
		float nd = field_dist(nb, FIELD_FLY);
		if (nd >= INF_DIST * 0.5) {
			continue;
		}
		uint other_n = count_of(cells[cidx(nb)]);
		float score = (nd - base) / ((d & 1) == 1 ? 1.41421 : 1.0)
			- FLY_FLOCK * sqrt(float(other_n) / float(cap)) - FLY_BUZZ * rand_at(c, 40u + uint(d));
		if (score < best_score) {
			best = d;
			best_score = score;
			best_room = room;
		}
	}
	if (best < 0) {
		return;
	}
	uint movable = wound_of(cell) > 0u ? n - 1u : n;
	uint amount = min(min(uint(ceil(float(n) * FLY_SHARE)), movable), best_room);
	if (amount > 0u) {
		intent[i] = INTENT_VALID | (group << 11u) | (amount << 3u) | uint(best);
	}
}

// --- Hidden diggers (underground layer) ----------------------------------------------

// A standing building within SURFACE_REACH of pixel c (sampled on three rings of eight), or the
// core within SURFACE_CORE along the diggers' field: a hidden stack here wants to come up.
bool near_target(ivec2 c) {
	if (field_dist(c, FIELD_DIG) < SURFACE_CORE) {
		return true;
	}
	if (p.buildings_block == 0u) {
		return false;
	}
	for (int r = 1; r <= 3; r++) {
		float reach = SURFACE_REACH * float(r) / 3.0;
		for (int d = 0; d < 8; d++) {
			ivec2 q = c + ivec2(round(vec2(DIRS[d]) * reach / length(vec2(DIRS[d]))));
			if (in_map(q) && building_on(q) != 0u) {
				return true;
			}
		}
	}
	return false;
}

// Room for hidden stack [param group] to come up on pixel c: no building, wall, core or bedrock on
// the ground there (rock is fine: it breaks as they surface), and the ground cell empty or holding
// the same group with room.
uint surface_room(ivec2 c, uint group) {
	uint m = mat_at(c);
	if (building_on(c) != 0u || m == M_WALL || m == M_CORE || m == M_BEDROCK) {
		return 0u;
	}
	uint above = cells[cidx_in(c, HL_GROUND)];
	uint above_n = count_of(above);
	if (above_n > 0u && group_of(above) != group) {
		return 0u;
	}
	uint cap = cap_of(group);
	return cap - min(above_n, cap);
}

// A hidden stack's move: down the diggers' field under rock, walls and buildings alike, at
// UNDER_MOVE_CHANCE, spreading a little like walkers. A stack that can surface here waits for the
// SURFACE pass instead.
void propose_under(ivec2 c, int i, uint cell, uint n, uint cap) {
	uint group = group_of(cell);
	if (near_target(c) && surface_room(c, group) > 0u) {
		return;
	}
	if (rand_at(c, 2u) >= UNDER_MOVE_CHANCE) {
		return;
	}
	float here = field_dist(c, FIELD_DIG);
	float base = here < INF_DIST * 0.5 ? here : 1.0e8;
	int best = -1;
	float best_score = 0.0;
	uint best_room = 0u;
	for (int d = 0; d < 8; d++) {
		ivec2 nb = c + DIRS[d];
		if (is_core(nb)) {
			best = d;
			best_score = -1.0e9;
			best_room = 255u;
			continue;
		}
		uint room = room_toward(c, d, group);
		if (room == 0u) {
			continue;
		}
		float nd = field_dist(nb, FIELD_DIG);
		if (nd >= INF_DIST * 0.5) {
			continue;
		}
		uint other_n = count_of(cells[cidx(nb)]);
		float score = (nd - base) / ((d & 1) == 1 ? 1.41421 : 1.0)
			+ p.crowd * (float(other_n) - float(n)) / float(cap) - p.jitter * rand_at(c, 50u + uint(d));
		if (score < best_score) {
			best = d;
			best_score = score;
			best_room = room;
		}
	}
	if (best < 0) {
		return;
	}
	uint amount = min(min(uint(ceil(float(n) * p.move_share)), n), best_room);
	if (amount > 0u) {
		intent[i] = INTENT_VALID | (group << 11u) | (amount << 3u) | uint(best);
	}
}

// SURFACE (after APPLY, over the underground layer): a hidden stack near a building or the core
// comes up onto the ground at its own pixel, as much of it as fits; rock there breaks into a pile
// (quietly: enemy digging makes no noise). One thread per pixel touches both of its cells, so no
// other pass races it.
void surface(ivec2 c) {
	int i = cidx_in(c, HL_UNDER);
	uint cell = cells[i];
	uint n = count_of(cell);
	if (n == 0u || !near_target(c)) {
		return;
	}
	uint group = group_of(cell);
	uint room = surface_room(c, group);
	if (room == 0u) {
		return;
	}
	uint w = imageLoad(world, c).r;
	uint m = mat_of(w);
	if (is_wearable(m) && !wear_rock_by(c, w, 1.0e6, false)) {
		return; // Someone else changed the pixel this tick: try again next tick.
	}
	uint up = min(n, room);
	int g = cidx_in(c, HL_GROUND);
	uint above = cells[g];
	cells[g] = make_stack(count_of(above) + up, group, count_of(above) > 0u ? wound_of(above) : 0u);
	cells[i] = make_stack(n - up, group, wound_of(cell));
}

// Each stack picks one neighbor to send part of itself to: down the flow field, toward emptier
// pixels, with jitter so the horde seethes instead of marching in lines. A stack whose way
// down is a building presses on it and bites it instead of moving.
void propose(ivec2 c) {
	int i = cidx(c);
	intent[i] = 0u;
	uint cell = cells[i];
	uint n = count_of(cell);
	if (n == 0u) {
		return;
	}
	if (L == HL_UNDER) {
		propose_under(c, i, cell, n, cap_of(group_of(cell)));
		return; // Nothing reaches them down there: no statuses, no pushes.
	}
	uint w0 = horde_status[i * HORDE_STATUS_WORDS];
	uint w1 = horde_status[i * HORDE_STATUS_WORDS + 1u];
	if (hstatus_ticks(w0, w1, ST_FROZEN) > 0u) {
		return; // Frozen ground holds its stack still, pushed or not.
	}
	if (((w1 >> HPUSH_SHIFT) & 0xFFu) > 0u) {
		uint push = w1 >> (HPUSH_SHIFT + 8u);
		bool strong = (push & HPUSH_STRONG) != 0u;
		if (pushed_move(c, i, cell, push & 7u, strong) || strong) {
			return; // A stack the shockwave can't move this tick still doesn't walk in.
		}
	}
	uint group = group_of(cell);
	uint cap = cap_of(group);
	bool flyer = L == HL_AIR;
	float fullness = float(n) / float(cap);
	float chance = flyer ? FLY_MOVE_CHANCE : p.move_chance * (0.6 + 0.4 * fullness);
	if (hstatus_ticks(w0, w1, ST_CHILLED) > 0u) {
		chance *= CHILL_SPEED;
	}
	uint ground_m = mat_at(c);
	if (!flyer) {
		chance = min(chance * ground_speed(ground_m), 1.0); // Wading and mud halve it, snow slows, ice speeds up.
	}
	if (rand_at(c, 2u) >= chance) {
		return;
	}
	if (flyer) {
		propose_flyer(c, i, cell, n, cap);
		return;
	}
	if (hkind_of(cell) == HK_DIGGER) {
		propose_digger(c, i, cell, n, cap);
		return;
	}
	float here = pixel_dist(c);
	// Stranded (no field here): any neighbor with a way on beats staying.
	float base = here < INF_DIST * 0.5 ? here : 1.0e8;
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
		uint other = cells[cidx(nb)];
		uint other_n = count_of(other);
		if (other_n > 0u && group_of(other) != group) {
			continue;
		}
		uint room = cap - min(other_n, cap);
		if (room == 0u) {
			continue;
		}
		float score = slope + p.crowd * (float(other_n) - float(n)) / float(cap);
		score -= p.jitter * (ground_m == M_ICE ? ICE_SLIP : 1.0) * rand_at(c, 3u + uint(d));
		if (score < best_score) {
			best_score = score;
			best = d;
			best_room = room;
		}
	}
	if (press >= 0 && (best < 0 || press_score < best_score - p.jitter)) {
		// Pressing on a building: every enemy in the stack bites it.
		uint s = building_on(c + DIRS[press]);
		atomicAdd(building_damage[s - 1u], int(kind_of(cell).bite * p.dt * 1000.0 * float(n)));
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
// empty pixel takes the first group that arrives, then only that group, up to its cap.
// The core takes everything.
void accept(ivec2 c) {
	int i = cidx(c);
	accepted[i] = 0u;
	bool core_cell = is_core(c);
	if (!core_cell && !open_here(c)) {
		return; // Closed in this layer: nobody comes in.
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
		uint it = intent[cidx(nb)];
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
		if (their_group != group || taken + amount > cap_of(group)) {
			continue;
		}
		taken += amount;
		mask |= 1u << d;
	}
	accepted[i] = mask;
}

// Applies the accepted moves on both sides; enemies that stepped into the core hit it. Also
// fills the targeting bins: every 8x8 workgroup lies inside one HORDE_BIN bin, so the group
// adds its count and its front pixel (closest to the core) once.
void apply(ivec2 c, bool inside) {
	uint lane = gl_LocalInvocationIndex;
	if (lane == 0u) {
		s_front = 0u;
	}
	barrier();
	uint alive = 0u;
	uint reached = 0u;
	uint core_hit = 0u;
	if (inside) {
		int i = cidx(c);
		uint cell = cells[i];
		uint n = count_of(cell);
		uint group = group_of(cell);
		uint wound = wound_of(cell);
		uint it = intent[i];
		if ((it & INTENT_VALID) != 0u) {
			uint dir = it & 7u;
			ivec2 target = c + DIRS[dir];
			if ((accepted[cidx(target)] & (1u << ((dir + 4u) & 7u))) != 0u) {
				n -= (it >> 3u) & 0xFFu;
			}
		}
		bool core_cell = is_core(c);
		uint arrived = 0u;
		uint mask = accepted[i];
		for (uint d = 0u; d < 8u; d++) {
			if ((mask & (1u << d)) != 0u) {
				uint their = intent[cidx(c + DIRS[d])];
				uint amount = (their >> 3u) & 0xFFu;
				arrived += amount;
				group = (their >> 11u) & 0xFFu;
				if (core_cell) {
					core_hit += amount * horde_kinds[min(group & 0xFu, HORDE_KINDS - 1u)].core_damage;
				}
			}
		}
		if (core_cell) {
			core_hit += n * kind_of(cell).core_damage;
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
		if (n > 0u) {
			atomicMax(s_front, horde_front_key(layer_dist(c), uvec2(c) % HORDE_BIN));
		}
	}
	s_alive[lane] = alive;
	s_core[lane] = reached;
	s_core_damage[lane] = core_hit;
	barrier();
	if (lane == 0u) {
		uint a = 0u;
		uint e = 0u;
		uint hurt = 0u;
		for (int k = 0; k < 64; k++) {
			a += s_alive[k];
			e += s_core[k];
			hurt += s_core_damage[k];
		}
		if (a > 0u) {
			atomicAdd(horde_stats[0], a);
			uint side = horde_bins_side(p.world_size);
			uvec2 bin = min(uvec2(gl_WorkGroupID.xy * 8u) / HORDE_BIN, uvec2(side - 1u));
			uint b = horde_bins_base(p.world_size, L) + bin.y * side + bin.x;
			atomicAdd(horde_bins[b], a);
			atomicMax(horde_bins[b + side * side], s_front);
		}
		if (e > 0u) {
			atomicAdd(horde_stats[1], e);
			atomicAdd(stats[0], hurt);
		}
	}
}

// --- Damage and kills (phase B) ---------------------------------------------------

// The Charge (slot + 1) whose recent blast covers pixel [param c], newest first; 0 = none.
// [param element] gets that blast's element.
uint blast_credit(ivec2 c, out uint element) {
	element = 0u;
	vec2 pos = vec2(c) + 0.5;
	uint who = 0u;
	uint newest = 0u;
	for (uint k = 0u; k < BLAST_SLOTS; k++) {
		Blast b = blasts[k];
		if (b.who != 0u && p.frame - b.frame < BLAST_MEMORY && b.frame >= newest
				&& distance(pos, b.pos) < b.radius + BLAST_REACH) {
			who = b.who;
			element = b.element;
			newest = b.frame;
		}
	}
	return who;
}

// Damage the horde took at pixel c heats its activity cell (tenths of HP), like the agents'.
void add_heat(ivec2 c, float amount) {
	uint side = heat_side(p.world_size);
	uvec2 h = min(uvec2(c) / HEAT_CELL, uvec2(side - 1u));
	atomicAdd(stats[HEAT_BASE + h.y * side + h.x], uint(amount * 10.0));
}

const ivec2 LAND_ORDER[9] = ivec2[9](ivec2(0, 0), ivec2(0, -1), ivec2(-1, 0), ivec2(1, 0), ivec2(0, 1),
	ivec2(-1, -1), ivec2(1, -1), ivec2(-1, 1), ivec2(1, 1));

// Drops [param units] of pile material [param mat] on pixel c, spilling to its neighbors when
// it is full (as debris.glsl lands a particle); a pixel that keeps changing is skipped.
void drop_pile(ivec2 c, uint mat, uint units) {
	uint left = units;
	for (int k = 0; k < 9 && left > 0u; k++) {
		ivec2 g = c + LAND_ORDER[k];
		if (!in_map(g)) {
			continue;
		}
		for (int attempt = 0; attempt < 4; attempt++) {
			uint w = imageLoad(world, g).r;
			uint m = mat_of(w);
			uint have = m == M_EMPTY ? 0u : (m == mat ? pile_of(w) : PILE_MAX);
			uint put = min(left, PILE_MAX - have);
			if (put == 0u) {
				break;
			}
			uint pile = make_cell(mat, have + put, shade_of(w)) | (w & MARK_BIT);
			if (imageAtomicCompSwap(world, g, w, pile) == w) {
				left -= put;
				break;
			}
		}
	}
}

// Sets off [param kind]'s death effect on pixel c by chance (fire ground, acid pool, EMP; plain and
// frost kinds have none): each of the [param killed] kills has DEATH_EFFECT_CHANCE, up to twice
// that from a full stack ([param fullness] before the kills), and at most one goes off.
void death_effect(ivec2 c, uint kind, uint killed, float fullness) {
	if (kind != EL_FIRE && kind != EL_ACID && kind != EL_ELECTRIC) {
		return;
	}
	float one = DEATH_EFFECT_CHANCE * (1.0 + clamp(fullness, 0.0, 1.0));
	if (rand_at(c, 32u) >= 1.0 - pow(1.0 - one, float(killed))) {
		return;
	}
	vec2 at = vec2(c) + 0.5;
	if (kind == EL_ELECTRIC) {
		mark_buildings(at, EMP_RADIUS + 1, STATUS_DARK, p.frame + EMP_TICKS);
	} else {
		element_burst(at, kind, 1, rand_u(c, 33u));
	}
}

// A frost stack chills the buildings round it (the agents' frost aura), re-marked every
// CHILL_EVERY ticks with a chance by [param fullness], so a thin frost trickle chills less often.
void frost_aura(ivec2 c, int i, float fullness) {
	if ((p.frame + uint(i)) % CHILL_EVERY == 0u && rand_at(c, 34u) < max(fullness, 0.25)) {
		mark_buildings(vec2(c) + 0.5, CHILL_RADIUS + 1, STATUS_CHILL, p.frame + CHILL_HOLD);
	}
}

// Turns the damage on pixel c into kills. The damage is hits from the damage buffer plus the
// ground the stack stands on (blast, fire, poison: every enemy in the stack takes it). Added to
// the top enemy's wound it kills one enemy per HP it covers; what is left wounds the next one.
// Each kill drops its rubble (and maybe an ore bit) into the ground right here.
// Ticks every timer in a status word down by one (a push's direction goes with its timer).
uint tick_down(uint w, bool push_word) {
	uint out_w = 0u;
	for (uint b = 0u; b < 4u; b++) {
		uint v = (w >> (b * 8u)) & 0xFFu;
		if (push_word && b == 3u) {
			v = ((out_w >> HPUSH_SHIFT) & 0xFFu) > 0u ? v : 0u;
		} else if (v > 0u) {
			v -= 1u;
		}
		out_w |= v << (b * 8u);
	}
	return out_w;
}

// Raises status [param k] of the pixel whose status words start at [param si] to at least
// [param seconds].
void raise_status(uint si, uint k, float seconds) {
	uint at = si + hstatus_word(k);
	uint shift = hstatus_shift(k);
	uint ticks = max((horde_status[at] >> shift) & 0xFFu, hstatus_ticks_for(seconds, p.dt));
	horde_status[at] = (horde_status[at] & ~(0xFFu << shift)) | (ticks << shift);
}

// What a Charge blast of [param element] does to the stack standing in it besides the damage (as
// horde_element in horde_hit.glslinc does for the other turrets); returns the damage multiplier.
float blast_element(uint si, uint element, bool wet) {
	if (element == EL_FIRE && !wet) {
		raise_status(si, ST_BURNING, FIRE_BURN_SECONDS);
	} else if (element == EL_FROST) {
		raise_status(si, wet ? ST_FROZEN : ST_CHILLED, wet ? FROST_FREEZE_SECONDS : FROST_CHILL_SECONDS);
	} else if (element == EL_ACID) {
		raise_status(si, ST_CORRODED, ACID_CORRODE_SECONDS);
	} else if (element == EL_POISON) {
		raise_status(si, ST_POISONED, POISON_SECONDS);
	} else if (element == EL_ELECTRIC && wet) {
		return LIGHTNING_WET;
	}
	return 1.0;
}

void take_damage(ivec2 c, bool inside) {
	uint killed = 0u;
	// Underground nothing hurts them and nothing marks them: no work at all.
	if (inside && L != HL_UNDER) {
		int i = cidx(c);
		uint raw = horde_damage[i];
		horde_damage[i] = 0u;
		uint cell = cells[i];
		uint n = count_of(cell);
		uint si = uint(i) * HORDE_STATUS_WORDS;
		uint w0 = horde_status[si];
		uint w1 = horde_status[si + 1u];
		uint m = mat_at(c);
		if (L == HL_AIR && m != M_BLAST) {
			m = M_EMPTY; // The air is above the ground: of what lies on it, only a blast reaches up.
		}
		if (n > 0u && m == M_WATER) {
			uint wet = hstatus_ticks_for(WATER_WET_SECONDS, p.dt);
			w0 = (w0 & ~0xFFu) | max(w0 & 0xFFu, wet);
		}
		if ((w0 & 0xFFu) > 0u) {
			w0 &= ~(0xFFu << hstatus_shift(ST_BURNING)); // Wet puts burning out.
		}
		bool burning = hstatus_ticks(w0, w1, ST_BURNING) > 0u;
		bool poisoned = hstatus_ticks(w0, w1, ST_POISONED) > 0u;
		if ((w0 | w1) != 0u) {
			horde_status[si] = tick_down(w0, false);
			horde_status[si + 1u] = tick_down(w1, true);
		}
		if (n > 0u) {
			HordeKind k = kind_of(cell);
			bool digger = hkind_of(cell) == HK_DIGGER; // Diggers shrug off poison, as the agents do.
			float hp = max(k.hp, 1.0e-3);
			float ground = m == M_BLAST ? BLAST_DPS * k.resist.z
				: (m == M_FIRE ? FIRE_DPS * k.fire : (m == M_LAVA ? LAVA_DPS * k.fire : (m == M_POISON && !digger ? POISON_DPS : 0.0)));
			ground *= p.dt * float(n);
			uint charge = 0u; // The Charge whose blast or fire this is (it earns the XP).
			if (ground > 0.0 && m != M_POISON) {
				uint element;
				charge = blast_credit(c, element);
				if (m == M_BLAST) {
					ground *= blast_element(si, element, hstatus_ticks(w0, w1, ST_WET) > 0u);
				}
			}
			float dot_loss = (burning && !is_hot(m) ? BURN_DPS * k.fire : 0.0) + (poisoned && !digger ? POISONED_DPS : 0.0);
			float dealt = float(raw) / 1000.0 + ground + dot_loss * p.dt * float(n);
			if (dealt > 0.0) {
				float pool = hp * float(n);
				if (charge > 0u) {
					atomicAdd(xp_gain[charge - 1u], uint(min(ground, pool) * 100.0));
				}
				add_heat(c, min(dealt, pool));
				float total = float(wound_of(cell)) / 65536.0 * hp + dealt;
				killed = uint(min(floor(total / hp), float(n)));
				uint left = n - killed;
				uint wound = left > 0u ? uint(clamp((total - float(killed) * hp) / hp, 0.0, 0.99998) * 65536.0) : 0u;
				cells[i] = make_stack(left, group_of(cell), wound);
				if (killed > 0u) {
					death_effect(c, hkind_of(cell), killed, float(n) / float(cap_of(group_of(cell))));
					uint rubble = stochastic(float(killed) * k.worth * p.salvage_scale, c, 30u);
					drop_pile(c, M_RUBBLE, rubble);
					uint bits = stochastic(float(killed) * k.ore_drop * p.ore_drop_scale, c, 31u);
					drop_pile(c, M_ORE_BITS, bits);
				}
			}
			if (hkind_of(cell) == EL_FROST && count_of(cells[i]) > 0u) {
				frost_aura(c, i, float(count_of(cells[i])) / float(cap_of(group_of(cell))));
			}
		}
	}
	uint lane = gl_LocalInvocationIndex;
	s_alive[lane] = killed;
	barrier();
	if (lane == 0u) {
		uint total_killed = 0u;
		for (int k = 0; k < 64; k++) {
			total_killed += s_alive[k];
		}
		if (total_killed > 0u) {
			atomicAdd(horde_stats[3], total_killed);
			atomicAdd(stats[1], total_killed);
		}
	}
}

// --- Drawing -----------------------------------------------------------------------

// Tints by status, as for the agents (agents.glsl): frozen, burning, chilled, poisoned, corroded, wet.
const vec3 ST_TINT[ST_COUNT] = vec3[ST_COUNT](vec3(0.3, 0.55, 1.0), vec3(1.0, 0.45, 0.1),
	vec3(0.65, 0.85, 1.0), vec3(0.9, 0.97, 1.0), vec3(0.75, 0.9, 0.2), vec3(0.6, 0.25, 0.8));
const uint ST_DRAW_ORDER[ST_COUNT] = uint[ST_COUNT](ST_FROZEN, ST_BURNING, ST_CHILLED, ST_POISONED, ST_CORRODED, ST_WET);

// The plain horde's pale grey (the look the user picked), else the kind's own color.
vec3 kind_color(uint kind) {
	return kind == HK_PLAIN ? vec3(0.86, 0.84, 0.8) : unpackUnorm4x8(horde_kinds[min(kind, HORDE_KINDS - 1u)].color).rgb;
}

// Smooth look: brightness by count on a log scale (one enemy, eight and a full stack all look
// different), with a faint shimmer so a still crowd stays alive. Textured look (p.look 1): each
// pixel shows bodies jostling, a grain that changes a few times a second and gets busier with
// the count, and dark gaps where a sparse stack shows the ground between bodies; the crowd's
// edge is outlined dark. Both hidden under fog.
// Hidden diggers raise the ground over them like a burrowing worm (user, 2026-12-21): a mound
// round each stack, BULGE_MIN px across for a lone digger up to BULGE_MAX for a full stack,
// lit from the top left (bright side, shadowed side), breathing slowly, with crumbs at its rim.
const float BULGE_MIN = 3.5;
const float BULGE_MAX = 6.0;
const int BULGE_REACH = 6; // ceil(BULGE_MAX): how far a pixel looks for a stack under it.
const float BULGE_LIGHT = 0.6; // Brightening on the lit flank (and darkening on the far one).
const float BULGE_GLOSS = 0.09; // Light added on the lit flank, so mounds show on dark ground too.
const float BULGE_RIM = 0.78; // The disturbed soil ring at a mound's foot is this dark.
const float BULGE_CRUMBS = 0.12; // Chance a rim pixel shows a dark crumb, changing a few times a second.

// How the mound over hidden stacks changes pixel [param c]: x multiplies its color, y adds light
// ((1, 0) = no mound). Reads the underground layer only where its targeting bins hold diggers, so
// empty land costs a few reads.
vec2 bulge_at(ivec2 c) {
	uint side = horde_bins_side(p.world_size);
	uint base = horde_bins_base(p.world_size, HL_UNDER);
	ivec2 lo = max(c - BULGE_REACH, ivec2(0)) / int(HORDE_BIN);
	ivec2 hi = min(c + BULGE_REACH, p.world_size - 1) / int(HORDE_BIN);
	uint near = 0u;
	for (int by = lo.y; by <= hi.y; by++) {
		for (int bx = lo.x; bx <= hi.x; bx++) {
			near += horde_bins[base + uint(by) * side + uint(bx)];
		}
	}
	if (near == 0u) {
		return vec2(1.0, 0.0);
	}
	const vec2 LIGHT = vec2(-0.7071, -0.7071); // Toward the light: up and left.
	float best = 0.0; // The highest mound over c wins the pixel.
	float shade = 1.0;
	float gloss = 0.0;
	float rim = 0.0;
	for (int dy = -BULGE_REACH; dy <= BULGE_REACH; dy++) {
		for (int dx = -BULGE_REACH; dx <= BULGE_REACH; dx++) {
			ivec2 s = c + ivec2(dx, dy);
			if (!in_map(s)) {
				continue;
			}
			uint cell = cells[cidx_in(s, HL_UNDER)];
			uint n = count_of(cell);
			if (n == 0u) {
				continue;
			}
			float level = float(n) / float(cap_of(group_of(cell)));
			uint seed = uint(s.x) * 7919u + uint(s.y) * 104729u;
			float breath = 0.9 + 0.1 * sin(float(p.frame) * 0.12 + float(seed % 628u) * 0.01);
			float radius = mix(BULGE_MIN, BULGE_MAX, level) * breath;
			vec2 off = vec2(-dx, -dy); // From the stack to c.
			float d = length(off);
			if (d > radius) {
				continue;
			}
			float h = 1.0 - (d / radius) * (d / radius);
			if (h <= best) {
				continue;
			}
			best = h;
			float facing = d > 0.0 ? dot(off / d, LIGHT) * (d / radius) : 0.0;
			shade = 1.0 + 0.15 * h + BULGE_LIGHT * facing * (1.0 - 0.5 * h);
			gloss = BULGE_GLOSS * max(facing, 0.0) + BULGE_GLOSS * 0.4 * h;
			rim = d / radius;
		}
	}
	if (best > 0.0 && rim > 0.75) {
		shade *= BULGE_RIM;
		gloss *= 0.5;
		uint beat = p.frame / 6u;
		if (rand01(hash3(uint(c.x) + uint(c.y) * 65536u, beat, 0x77u)) < BULGE_CRUMBS) {
			shade *= 0.6;
		}
	}
	return vec2(shade, gloss);
}

// One pass for every layer, so the topmost wins the pixel: the air over the ground, the ground over
// the bulge of hidden stacks.
void render(ivec2 c) {
	uint seen = imageLoad(vis, c).r;
	uint layer = HL_UNDER + 1u;
	uint cell = 0u;
	if ((seen & 2u) != 0u && count_of(cells[cidx_in(c, HL_AIR)]) > 0u) {
		layer = HL_AIR;
	} else if ((seen & 1u) != 0u && count_of(cells[cidx_in(c, HL_GROUND)]) > 0u) {
		layer = HL_GROUND;
	} else if ((seen & 1u) != 0u) {
		// Hidden diggers: the ground (or rock) bulges over them; it keeps its own tag for lighting.
		vec2 bulge = bulge_at(c);
		if (bulge != vec2(1.0, 0.0)) {
			vec4 ground = imageLoad(color_out, c);
			imageStore(color_out, c, vec4(clamp(ground.rgb * bulge.x + bulge.y, 0.0, 1.0), ground.a));
		}
		return;
	}
	if (layer > HL_UNDER) {
		return;
	}
	int ci = cidx_in(c, layer);
	cell = cells[ci];
	uint n = count_of(cell);
	bool flyer = layer == HL_AIR;
	float level = log2(1.0 + float(n)) / log2(1.0 + float(cap_of(group_of(cell))));
	vec3 base = kind_color(hkind_of(cell));
	vec3 color;
	if (p.look == 1u) {
		uint beat = (p.frame + rand_u(c, 21u) % 8u) / 8u; // Each pixel shuffles on its own beat.
		float grain = rand01(hash3(uint(c.x) + uint(c.y) * 65536u, beat, 0x51u));
		bool gap = grain > 0.35 + 0.65 * level; // Sparse stacks show ground between bodies.
		if (gap) {
			return;
		}
		bool edge = false;
		for (int d = 0; d < 8; d += 2) {
			ivec2 nb = c + DIRS[d];
			edge = edge || (in_map(nb) && count_of(cells[cidx_in(nb, layer)]) == 0u);
		}
		float shade = 0.55 + 0.45 * grain + 0.25 * level;
		color = base * shade * (edge ? 0.55 : 1.0);
	} else {
		float shimmer = 0.9 + 0.2 * rand_at(c, 20u);
		color = base * (0.35 + 0.65 * level) * shimmer;
	}
	// The strongest status on the stack's cell tints it, as agents are tinted.
	uint w0 = horde_status[uint(ci) * HORDE_STATUS_WORDS];
	uint w1 = horde_status[uint(ci) * HORDE_STATUS_WORDS + 1u];
	for (uint s = 0u; s < ST_COUNT; s++) {
		uint k = ST_DRAW_ORDER[s];
		if (hstatus_ticks(w0, w1, k) > 0u) {
			float flicker = k == ST_BURNING ? 0.35 + 0.3 * rand_at(c, 22u) : 0.55;
			color = mix(color, ST_TINT[k] * max(max(color.r, color.g), color.b), flicker);
			break;
		}
	}
	if (flyer) {
		color *= 0.8 + 0.4 * rand_at(c, 23u); // Wings: a quick flicker.
	}
	imageStore(color_out, c, vec4(color, flyer ? TAG_FLYER : TAG_UNIT));
}

void main() {
	ivec2 c = ivec2(gl_GlobalInvocationID.xy);
	L = min(gl_GlobalInvocationID.z, HORDE_LAYERS - 1u);
	if (p.mode == MODE_APPLY) {
		// Every thread reaches the barriers inside, so no early return here.
		apply(c, in_map(c));
		return;
	}
	if (p.mode == MODE_DAMAGE) {
		take_damage(c, in_map(c));
		return;
	}
	if (p.mode == MODE_SPAWN || p.mode == MODE_SPAWN_AREA) {
		// Dispatched over the ring's bounding box only, in the layer its kind spawns in.
		c += ivec2(floor(p.spawn_at - p.spawn_radius));
		L = hspawn_layer(p.spawn_kind);
	}
	if (!in_map(c)) {
		return;
	}
	if (p.mode == MODE_SPAWN_AREA) {
		spawn_area(c);
	} else if (p.mode == MODE_SPAWN) {
		spawn(c);
	} else if (p.mode == MODE_PROPOSE) {
		propose(c);
	} else if (p.mode == MODE_ACCEPT) {
		accept(c);
	} else if (p.mode == MODE_SURFACE) {
		surface(c);
	} else if (p.mode == MODE_RENDER) {
		render(c);
	}
}
