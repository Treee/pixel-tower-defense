#[compute]
#version 450
// Moves every enemy agent along the flow field, applies turret and terrain damage, lets
// diggers chew through stone and walls, files each agent into the spatial grid for
// turret targeting, and draws its pixels (fewer as it loses HP) over the world colors.
#include "common.glslinc"
#include "cocoon.glslinc"
#include "turret_common.glslinc"

layout(local_size_x = 256) in;
layout(set = 0, binding = 0, r32ui) uniform restrict uimage2D world;
layout(set = 0, binding = 1, r32f) uniform restrict readonly image2D dist;
// Sappers' distance field: to the nearest standing building (or the core).
layout(set = 0, binding = 18, r32f) uniform restrict readonly image2D sap_dist;
// Flyers' distance field: only bedrock blocks them.
layout(set = 0, binding = 19, r32f) uniform restrict readonly image2D fly_dist;
// Alternate routes to the core for big waves (flow_relax.glsl with a noise-warped cost): each
// ground enemy keeps to one of these or the true field (route 0), by its seed.
layout(set = 0, binding = 20, r32f) uniform restrict readonly image2D route1_dist;
layout(set = 0, binding = 21, r32f) uniform restrict readonly image2D route2_dist;
layout(set = 0, binding = 2, rgba8) uniform restrict writeonly image2D color_out;
layout(set = 0, binding = 7, rg32f) uniform restrict readonly image2D height;
// Fog of war: bit 0 ground visible, bit 1 air visible. Agents out of sight aren't drawn.
layout(set = 0, binding = 9, r32ui) uniform restrict readonly uimage2D vis;

// Must match GpuWorld.AGENT_BYTES (32 bytes).
struct Agent {
	vec2 pos;
	vec2 dir;
	float hp;
	uint kind; // Its variant's base kind (copied so turrets can filter without a lookup).
	uint seed;
	uint variant; // Its slot in the variant table.
};
layout(set = 0, binding = 3, std430) restrict buffer Agents {
	Agent agents[];
};
// Enemy variants (GpuWorld.set_variants): how many of each slot may spawn this tick, then the
// variants themselves.
layout(set = 0, binding = 15, std430) restrict readonly buffer Variants {
	uint spawn_counts[VARIANT_SLOTS];
	Variant variants[];
};

// Turret damage this tick, in thousandths of HP (atomic adds from the turret pass).
layout(set = 0, binding = 4, std430) restrict buffer Damage {
	uint damage[];
};
// Spatial grid: per-bin agent counts (cleared each tick) and fixed-capacity agent lists.
layout(set = 0, binding = 5, std430) restrict buffer BinCounts {
	uint bin_counts[];
};
layout(set = 0, binding = 6, std430) restrict writeonly buffer BinItems {
	uint bin_items[];
};
// XP from blast and fire damage per turret slot, in hundredths (the turrets pass moves it into
// the turret record).
layout(set = 0, binding = 11, std430) restrict buffer XpGain {
	uint xp_gain[];
};
// Recent mortar blasts (written by the turrets pass): blast and fire damage is credited to the
// mortar that fired.
layout(set = 0, binding = 13, std430) restrict readonly buffer Blasts {
	uint blast_head;
	uint blast_pad[7];
	Blast blasts[];
};
// Buildings: their records (to skip wrecked ones), their footprints (slot + 1 per pixel, see
// occupancy.glsl), and the damage ground enemies bite into them (thousandths of HP).
layout(set = 0, binding = 16, std430) restrict readonly buffer Turrets {
	Turret turrets[];
};
layout(set = 0, binding = 10, r32ui) uniform restrict readonly uimage2D occupancy;
layout(set = 0, binding = 12, std430) restrict buffer BuildingDamage {
	int building_damage[];
};
// Chill and EMP frames per building (see STATUS_CHILL in common.glslinc).
layout(set = 0, binding = 17, std430) restrict buffer BuildingStatus {
	uint building_status[];
};
// Flying debris thrown from kills and hits (moved and landed by debris.glsl).
layout(set = 0, binding = 14, std430) restrict buffer Debris {
	uint debris_head;
	uint debris_pad[3];
	Particle particles[];
};

// Enemy status, AGENT_STATUS_WORDS per agent (see common.glslinc): this pass counts the timers
// down, takes the push, applies the effects and clears an agent's words when it respawns.
layout(set = 0, binding = 23, std430) restrict buffer AgentStatus {
	uint agent_status[];
};

layout(push_constant, std430) uniform Params {
	ivec2 world_size;
	ivec2 flow_size;
	uint cell_px;
	uint active_count;
	uint frame;
	float dt;
	uint bins;
	uint bin_px;
	uint bin_cap;
	uint buildings_block; // 1 = buildings block ground enemies, who bite them (0 in the perf scene).
	float nest_angle; // Where nest_place should go: a direction from the core (radians).
	float speed_scale;
	uint auto_respawn; // 1 = every dead agent respawns at once (perf test mode).
	float core_radius;
	uint frozen; // 1 = the game is paused: only draw the agents where they are.
	uint spawn_mode; // GpuWorld.SpawnMode: 0 the wave's sites, 1 map edges, 2 around spawn_at.
	float spawn_at_x;
	float spawn_at_y;
	uint seed; // The world's seed and cocoon shape (as generated): spawns go outside the cocoon.
	float cocoon_size; // 0 = no cocoon: spawns use the outer quarter of the map; < 0 = the closed underground world: only nests and dens spawn.
	uint site_nests; // Byte i: the nest slot + 1 site i spawns around (0 = its direction only).
	float tunnel_width;
	uint nest_place; // A structure slot (nest or den) + 1 to place this tick (out of sight, near nest_angle); 0 = none.
	float salvage_scale; // Debris efficiency: share of a kill's rubble that drops (upgrade).
	float ore_drop_scale; // Multiplies ORE_DROP (1 = base chances).

	// Bits 0-15: agents below this index are enemy buildings (STRUCTURE_SLOTS in the game, 0 in
	// the perf scene). Bits 16-23: alternate route fields in use (0-2; the push block is full).
	uint structure_slots_routes;
	vec4 sites; // The wave's spawn sites: x, y, z directions from the core (radians), w how many.
} p;

// Per-tick counters read back by the CPU: 0 core damage, 1 kills, 2 rubble collected,
// 3 agents alive, 4 spawn slots used, 5 ore bits collected by the core (collect.glsl),
// 6 pile units dissolved by acid (here and world_step.glsl), 7 nests destroyed (bit per slot),
// 8 structures placed (bit per slot; nests and dens), 9 + 2 * slot the placed one's position
// (float bits), then STAT_STRUCTURES_HIT (bit per slot damaged this tick).
layout(set = 0, binding = 8, std430) restrict buffer Stats {
	uint stats[];
};

// Damage an enemy took at [param at] heats its activity cell (tenths of HP).
void add_heat(vec2 at, float amount) {
	if (amount <= 0.0) {
		return;
	}
	uint side = (uint(p.world_size.x) + HEAT_CELL - 1u) / HEAT_CELL;
	uvec2 c = min(uvec2(max(at, vec2(0.0))) / HEAT_CELL, uvec2(side - 1u));
	atomicAdd(stats[HEAT_BASE + c.y * side + c.x], uint(amount * 10.0));
}

// Kinds: 0 swarm, 1 multipixel, 2 digger (chews rock, poison-immune), 3 flyer (ignores terrain).
// Everything else about a body (HP, speed, size, color, drops) comes from its variant.
// Most pieces one kill throws; its worth is split between them (each lands as a pile).
const uint MAX_SPILL = 16u;
// Most essence shards a den boss throws (taken out of its MAX_SPILL).
const uint ESSENCE_SPILL = 6u;

// Throws [param amount] units of [param mat] out of [param from] in a random direction at about
// [param speed] px/s; debris.glsl moves it and lands it in the world as a pile.
void throw_debris(vec2 from, uint mat, uint amount, float speed, uint seed) {
	uint slot = atomicAdd(debris_head, 1u) % DEBRIS_SLOTS;
	float angle = rand01(hash(seed)) * 6.2831853;
	float s = speed * (0.4 + 1.2 * rand01(hash(seed + 1u)));
	particles[slot] = Particle(from, vec2(cos(angle), sin(angle)) * s, mat, 8u + hash(seed + 2u) % 12u, amount, 0u);
}

// The mortar (slot + 1) whose recent blast covers [param pos], newest first; 0 = none.
uint blast_credit(vec2 pos) {
	uint who = 0u;
	uint newest = 0u;
	for (uint i = 0u; i < BLAST_SLOTS; i++) {
		Blast b = blasts[i];
		if (b.who != 0u && p.frame - b.frame < BLAST_MEMORY && b.frame >= newest
				&& distance(pos, b.pos) < b.radius + BLAST_REACH) {
			who = b.who;
			newest = b.frame;
		}
	}
	return who;
}

// A fire or acid enemy's death leaves a splash of burning ground or acid around [param at]:
// a rough disk a bit wider than its body, on open ground (never over rock or liquids). Fire
// skips piles; acid takes one bite (ACID_PILE_BITE units) out of each pile it lands on.
// Buildings in it take damage (turrets.glsl).
// Radius = BURST_BASE + body size (a swarm 4 px, a 5 px body 8 px); share of cells it fills.
// Acid pools are half that radius (user, 2026-12-15: they were too big).
const int BURST_BASE = 3;
const float BURST_FILL = 0.85;
void death_burst(vec2 at, Variant v, uint seed) {
	uint el = element_of(v);
	if (el != EL_FIRE && el != EL_ACID) {
		return;
	}
	int r = BURST_BASE + int(body_size(v));
	if (el == EL_ACID) {
		r = (r + 1) / 2;
	}
	ivec2 g0 = ivec2(at);
	for (int dy = -r; dy <= r; dy++) {
		for (int dx = -r; dx <= r; dx++) {
			ivec2 g = g0 + ivec2(dx, dy);
			if (dx * dx + dy * dy > r * r || any(lessThan(g, ivec2(0))) || any(greaterThanEqual(g, p.world_size))
					|| rand01(hash(seed + uint((dy + r) * 32 + dx + r))) > BURST_FILL) {
				continue;
			}
			uint c = imageLoad(world, g).r;
			uint m = mat_of(c);
			if (el == EL_ACID && is_debris(m)) {
				atomicAdd(stats[STAT_ACID_ATE], min(pile_of(c), ACID_PILE_BITE));
				imageStore(world, g, uvec4(bitten_pile(c)));
			} else if (m == M_EMPTY || m == M_SMOKE || (el == EL_FIRE && m == M_GRASS)) {
				imageStore(world, g, uvec4(make_cell(el == EL_FIRE ? M_FIRE : M_ACID, 255u, shade_of(c))));
			}
		}
	}
}

// Frost aura: a living frost enemy chills every building whose footprint comes within
// CHILL_RADIUS + body size of it, re-marked every CHILL_EVERY ticks for CHILL_HOLD ticks
// (so the chill lifts about 0.15 s after it leaves).
const int CHILL_RADIUS = 6;
const uint CHILL_EVERY = 6u;
const uint CHILL_HOLD = 9u;
// EMP: an electric enemy's death darkens every building whose footprint comes within
// EMP_RADIUS + body size, for EMP_TICKS (1.5 s). EMPs don't stack: a building can't be
// darkened again until EMP_IMMUNE ticks (5 s) after its last EMP wore off, so a stream of
// electric kills can't keep a section dark.
const int EMP_RADIUS = 5;
const uint EMP_TICKS = 90u;
const uint EMP_IMMUNE = 300u;

// Sets [param field] of every building footprint within [param r] of [param at] to last
// until frame [param until]. Samples every 3 px (footprints are 7 px wide, so none slips
// between samples), plus the disk's edge.
void mark_buildings(vec2 at, int r, uint field, uint until) {
	if (p.buildings_block == 0u) {
		return;
	}
	ivec2 g0 = ivec2(at);
	for (int dy = -r; dy <= r; dy += 3) {
		for (int dx = -r; dx <= r; dx += 3) {
			if (dx * dx + dy * dy > (r + 2) * (r + 2)) {
				continue;
			}
			uint s = imageLoad(occupancy, clamp(g0 + ivec2(dx, dy), ivec2(0), p.world_size - 1)).r;
			if (s != 0u) {
				uint at_slot = (s - 1u) * 2u + field;
				uint last = building_status[at_slot];
				if (field == STATUS_DARK && last != 0u && p.frame < last + EMP_IMMUNE && last != until) {
					continue; // Dark now or recovering from an EMP (kills this same tick still count).
				}
				if (last < until) { // Read first: many enemies mark the same building.
					atomicMax(building_status[at_slot], until);
				}
			}
		}
	}
}

// Rubble a kill of [param v] throws, cut by the debris efficiency; the fraction is rounded at
// random ([param roll] in 0..1), so on average a kill drops exactly its worth.
uint salvage_of(Variant v, float roll) {
	return uint(floor(v.worth * p.salvage_scale + roll));
}

uint material_at(vec2 pos) {
	ivec2 g = clamp(ivec2(pos), ivec2(0), p.world_size - 1);
	return mat_of(imageLoad(world, g).r);
}

// The standing building (slot + 1) whose footprint covers [param pos]; 0 = none.
uint building_at(vec2 pos) {
	if (p.buildings_block == 0u) {
		return 0u;
	}
	uint s = imageLoad(occupancy, clamp(ivec2(pos), ivec2(0), p.world_size - 1)).r;
	return (s == 0u || is_wrecked(turrets[s - 1u])) ? 0u : s;
}

// Natural rock (stone, ore, bedrock): flyers and bosses can't cross it (user, 2026-12-17: no
// sky underground; bosses crush buildings and walls, not rock).
bool rock_at(vec2 pos) {
	return is_opaque(material_at(pos));
}

// Rock, walls, the core or a standing building: ground enemies can't step there.
bool blocked_at(vec2 pos) {
	return is_solid(material_at(pos)) || building_at(pos) != 0u;
}

float height_at(vec2 pos) {
	return imageLoad(height, clamp(ivec2(pos), ivec2(0), p.world_size - 1)).r;
}

// Stepping from one pixel into the next across a height jump bigger than CLIFF_STEP.
bool is_cliff(vec2 from, vec2 to) {
	return ivec2(to) != ivec2(from) && abs(height_at(to) - height_at(from)) > CLIFF_STEP;
}

float dist_at(ivec2 f) {
	if (f.x < 0 || f.y < 0 || f.x >= p.flow_size.x || f.y >= p.flow_size.y) {
		return INF_DIST;
	}
	return imageLoad(dist, f).r;
}

float fly_at(ivec2 f) {
	if (f.x < 0 || f.y < 0 || f.x >= p.flow_size.x || f.y >= p.flow_size.y) {
		return INF_DIST;
	}
	return imageLoad(fly_dist, f).r;
}

// The field an agent follows: sappers head for buildings, everyone else for the core along
// their [param route] (0 the true field; 1-2 the alternates, when in use and filled in here).
float flow_at(ivec2 f, bool sapper, uint route) {
	if (f.x < 0 || f.y < 0 || f.x >= p.flow_size.x || f.y >= p.flow_size.y) {
		return INF_DIST;
	}
	if (sapper) {
		return imageLoad(sap_dist, f).r;
	}
	if (route == 1u) {
		return imageLoad(route1_dist, f).r;
	}
	if (route == 2u) {
		return imageLoad(route2_dist, f).r;
	}
	return dist_at(f);
}

uint route_count() {
	return (p.structure_slots_routes >> 16) & 0xFFu;
}

// Each ground enemy's route for its life (by its seed); route 0 when the alternates are off.
// An alternate that hasn't reached the enemy yet (it was just switched on) falls back to 0.
uint route_of(Agent a, ivec2 f) {
	uint route = route_count() == 0u ? 0u : hash(a.seed + 911u) % (route_count() + 1u);
	if (route != 0u && flow_at(f, false, route) >= INF_DIST * 0.5) {
		route = 0u;
	}
	return route;
}

// Wobble: each enemy drifts to its own side of its route and sways at its own pace, so a big
// wave reads as a crowd rather than one line. Strength relative to the route's pull.
const float WOBBLE = 0.45;
const float WOBBLE_SPEED_SPREAD = 0.15; // Each enemy's own pace: +-15% speed.
vec2 wobble(Agent a, vec2 want) {
	float side = rand01(hash(a.seed + 313u)) * 2.0 - 1.0;
	float pace = 0.6 + 1.4 * rand01(hash(a.seed + 517u)); // Radians per second.
	float sway = sin(float(p.frame) * p.dt * pace + rand01(hash(a.seed + 719u)) * 6.2832);
	vec2 across = vec2(-want.y, want.x);
	return normalize(want + across * WOBBLE * (0.6 * side + 0.4 * sway));
}

// Adds [param amount] (thousandths of HP) once to every standing building whose footprint
// comes within [param r] of [param at] (sampled every 2 px; at most 8 buildings).
void hit_buildings(vec2 at, int r, int amount) {
	uint hit[8];
	uint hits = 0u;
	ivec2 g0 = ivec2(at);
	for (int dy = -r; dy <= r; dy += 2) {
		for (int dx = -r; dx <= r; dx += 2) {
			if (dx * dx + dy * dy > (r + 1) * (r + 1)) {
				continue;
			}
			uint s = building_at(vec2(g0 + ivec2(dx, dy)) + 0.5);
			bool seen = s == 0u;
			for (uint i = 0u; i < hits && !seen; i++) {
				seen = hit[i] == s;
			}
			if (!seen && hits < 8u) {
				hit[hits] = s;
				hits++;
				atomicAdd(building_damage[s - 1u], amount);
			}
		}
	}
}

// A sapper against a building blows up: the building it touches (slot + 1 = [param building])
// takes its bite times SAP_BLAST_SECONDS, and a small blast flashes in the world (it breaks
// rock and hurts enemies caught in it like a mortar's). Only that building (user, 2026-12-15:
// a blast hitting everything within 5 px chain-ruined packed fronts, 26-55 ruins a wave late).
// The sapper dies and drops its rubble as any kill.
const float SAP_BLAST_SECONDS = 6.0;
const int SAP_FLASH = 2;
void sapper_blast(vec2 at, Variant v, uint building) {
	atomicAdd(building_damage[building - 1u], int(v.bite * SAP_BLAST_SECONDS * 1000.0));
	ivec2 g0 = ivec2(at);
	for (int dy = -SAP_FLASH; dy <= SAP_FLASH; dy++) {
		for (int dx = -SAP_FLASH; dx <= SAP_FLASH; dx++) {
			ivec2 g = g0 + ivec2(dx, dy);
			if (dx * dx + dy * dy > SAP_FLASH * SAP_FLASH || any(lessThan(g, ivec2(0))) || any(greaterThanEqual(g, p.world_size))) {
				continue;
			}
			uint c = imageLoad(world, g).r;
			if (mat_of(c) != M_CORE && mat_of(c) != M_BEDROCK) { // Bedrock never breaks.
				imageStore(world, g, uvec4(make_cell(M_BLAST, 5u, shade_of(c))));
			}
		}
	}
}

// A boss crushes what its body covers: walls under it break into rubble (a share of them each
// tick), and buildings under it take its crush damage (Variant.bite per second). Natural rock
// stops it (user, 2026-12-17).
const float BOSS_CARVE = 0.25;
void boss_crush(vec2 at, Variant v, uint seed) {
	int half_size = int(body_size(v)) / 2;
	hit_buildings(at, half_size, int(v.bite * p.dt * 1000.0));
	ivec2 g0 = ivec2(at);
	for (int dy = -half_size; dy <= half_size; dy++) {
		for (int dx = -half_size; dx <= half_size; dx++) {
			ivec2 g = g0 + ivec2(dx, dy);
			if (any(lessThan(g, ivec2(0))) || any(greaterThanEqual(g, p.world_size))) {
				continue;
			}
			uint c = imageLoad(world, g).r;
			uint m = mat_of(c);
			if (m == M_WALL && rand01(hash(seed + uint((dy + 32) * 64 + dx + 32))) < BOSS_CARVE) {
				imageStore(world, g, uvec4(make_cell(M_RUBBLE, 0u, shade_of(c))));
			}
		}
	}
}

vec2 edge_point(uint h) {
	float t = rand01(h);
	vec2 s = vec2(p.world_size - 1);
	uint side = (h >> 24) % 4u;
	if (side == 0u) return vec2(t * s.x, 0.5);
	if (side == 1u) return vec2(t * s.x, s.y - 0.5);
	if (side == 2u) return vec2(0.5, t * s.y);
	return vec2(s.x - 0.5, t * s.y);
}

// Spawn sites (user, 2026-12-15): enemies spawn in the land outside the cocoon (the outer
// quarter of the map without one), in the wave's directions, never on ground a building sees.
// SITE_MARGIN keeps them off the cocoon's rim; each site's arc is SITE_SPREAD either way and
// widens when no spot is found.
const float SITE_MARGIN = 6.0;
const float SITE_SPREAD = 0.2;

// A spot in the outer land in direction [param angle] from the core: past the cocoon's edge,
// short of the map's border.
vec2 ring_point(float angle, uint h) {
	vec2 center = vec2(p.world_size) * 0.5;
	vec2 dir = vec2(cos(angle), sin(angle));
	vec2 room = (center - 2.0) / max(abs(dir), vec2(1e-4)); // To the border along dir.
	float outer = min(room.x, room.y);
	float inner = p.cocoon_size > 0.0
		? cocoon_edge(dir, p.seed, float(p.world_size.x), p.cocoon_size) + SITE_MARGIN
		: outer * 0.75;
	return center + dir * mix(min(inner, outer), outer, rand01(h));
}

// Ground some building (or the core) sees: nothing spawns there.
bool seen_at(vec2 pos) {
	return imageLoad(vis, clamp(ivec2(pos), ivec2(0), p.world_size - 1)).r != 0u;
}

// A spawn spot: open ground (not inside rock) in a cell with a path to the core.
bool has_path(vec2 pos) {
	return !is_solid(material_at(pos)) && dist_at(ivec2(pos) / int(p.cell_px)) < INF_DIST * 0.5;
}

// Enemy buildings (user, 2026-12-15), nests and dens alike: placed out in the land beyond the
// cocoon on unseen ground with a path to the core, at least NEST_SPACING from each other;
// enemies spawn NEST_RING around them (a wave around its nests, a horde around its den).
const float NEST_SPACING = 40.0;
const float NEST_SPREAD = 0.25;
const float NEST_RING = 5.0;
const float NEST_BORDER = 12.0; // Least distance from the map's border.

bool nest_alive(uint slot) {
	return slot < (p.structure_slots_routes & 0xFFFFu) && agents[slot].hp > 0.0;
}

float nest_radius(uint slot) {
	return float(body_size(variants[VARIANT_SLOTS + slot])) * 0.5;
}

// Places nest [param slot] near nest_angle (the arc widening with each try, the last tries
// anywhere out there). False if no spot was found this tick (the CPU asks again).
bool place_nest(inout Agent a, uint slot) {
	uint h = hash3(slot, p.frame, 4049u);
	for (uint attempt = 0u; attempt < 24u; attempt++) {
		uint r = hash(h + attempt * 2741u);
		float angle = attempt < 18u
			? p.nest_angle + (rand01(r) - 0.5) * 2.0 * NEST_SPREAD * float(1u + attempt / 3u)
			: rand01(r) * 6.2831853;
		vec2 pos = ring_point(angle, hash(r + 1u));
		vec2 room = min(pos, vec2(p.world_size) - pos);
		if (min(room.x, room.y) < NEST_BORDER || !has_path(pos) || seen_at(pos)) {
			continue;
		}
		bool apart = true;
		for (uint j = 0u; j < (p.structure_slots_routes & 0xFFFFu); j++) {
			if (j != slot && nest_alive(j) && distance(agents[j].pos, pos) < NEST_SPACING) {
				apart = false;
			}
		}
		if (apart) {
			a.pos = pos;
			a.variant = VARIANT_SLOTS + slot;
			a.kind = variants[a.variant].kind;
			a.hp = variants[a.variant].max_hp;
			a.dir = vec2(a.hp, 0.0); // The max HP it was built with (see run_nest).
			a.seed = h;
			return true;
		}
	}
	return false;
}

// A spawn spot around living nest [param slot] (open ground with a path), or false.
bool near_nest(uint slot, uint h, out vec2 pos) {
	vec2 at = agents[slot].pos;
	float inner = nest_radius(slot) + 1.0;
	for (uint attempt = 0u; attempt < 12u; attempt++) {
		uint r = hash(h + attempt * 6151u);
		float angle = rand01(r) * 6.2831853;
		pos = clamp(at + vec2(cos(angle), sin(angle)) * (inner + rand01(hash(r)) * NEST_RING),
			vec2(0.5), vec2(p.world_size) - 0.5);
		if (has_path(pos)) {
			return true;
		}
	}
	return false;
}

// Whether structure [param slot] has a path to the core: open ground on the ring its enemies
// spawn on (see near_nest) that reaches the flow field.
bool structure_open(uint slot) {
	vec2 at = agents[slot].pos;
	float r = nest_radius(slot) + 3.0;
	for (uint i = 0u; i < 8u; i++) {
		float angle = float(i) * 0.7853982;
		if (has_path(clamp(at + vec2(cos(angle), sin(angle)) * r, vec2(0.5), vec2(p.world_size) - 0.5))) {
			return true;
		}
	}
	return false;
}

// A den out of sight still shows (user, 2026-12-15): a faint violet speck at its heart that
// flashes into a small star every DEN_TWINKLE_TICKS or so (each den on its own beat), so the
// player can see where not to build before a building's sight reaches it.
#define DEN_TWINKLE_TICKS 150.0
#define DEN_TWINKLE_SHARE 0.18
void draw_den_twinkle(Agent a, Variant v) {
	float t = fract(float(p.frame) / DEN_TWINKLE_TICKS + rand01(a.seed));
	float flash = t < DEN_TWINKLE_SHARE ? pow(sin(t / DEN_TWINKLE_SHARE * 3.14159), 2.0) : 0.0;
	vec3 tint = vec3(0.95, 0.7, 1.0); // Bright violet: it must read against dark, fogged rock.
	int arm = 1 + int(round(2.0 * flash)); // A small plus at rest (unlike 1 px ore sparkles), a star when it flashes.
	for (int i = -arm; i <= arm; i++) {
		for (int axis = 0; axis < 2; axis++) {
			if (i == 0 && axis == 1) {
				continue; // The middle once.
			}
			ivec2 q = ivec2(a.pos) + (axis == 0 ? ivec2(i, 0) : ivec2(0, i));
			if (q.x < 0 || q.y < 0 || q.x >= p.world_size.x || q.y >= p.world_size.y) {
				continue;
			}
			float fade = 1.0 - float(abs(i)) / float(arm + 1);
			float glow = i == 0 ? 0.85 + 0.15 * flash : max(flash * fade, 0.5);
			if (glow > 0.02) {
				imageStore(color_out, q, vec4(tint * glow, TAG_GLOW));
			}
		}
	}
}

// A nest or den: a round mound in its record's color with a heart that pulses and glows while
// it spawns (nests always, dens while awake; a sleeping den's heart is dark), losing pixels as
// it is hurt; hidden by fog like any ground enemy.
void draw_nest(Agent a) {
	Variant v = variants[a.variant];
	if ((imageLoad(vis, clamp(ivec2(a.pos), ivec2(0), p.world_size - 1)).r & 1u) == 0u) {
		if (is_den(v) && !is_empty_den(v)) {
			draw_den_twinkle(a, v);
		}
		return;
	}
	float r = float(body_size(v)) * 0.5;
	int s = int(ceil(r));
	float health = clamp(a.hp / v.max_hp, 0.0, 1.0);
	bool lit = is_nest(v) || is_awake(v);
	float pulse = 0.5 + 0.5 * sin(float(p.frame) * (is_awake(v) ? 0.2 : 0.08));
	for (int y = -s; y <= s; y++) {
		for (int x = -s; x <= s; x++) {
			float d = length(vec2(x, y));
			ivec2 q = ivec2(a.pos) + ivec2(x, y);
			if (d > r || q.x < 0 || q.y < 0 || q.x >= p.world_size.x || q.y >= p.world_size.y) {
				continue;
			}
			uint ph = hash(a.seed + uint((y + 16) * 33 + x + 16) * 31u);
			if (d > 1.5 && rand01(ph) > health + 0.05) {
				continue; // Hurt: pixels fall away (the heart stays to the end).
			}
			float edge = d / max(r, 1.0);
			vec3 col = v.color.rgb * mix(1.1, 0.45, edge) * (0.85 + 0.3 * rand01(hash(ph)));
			float tag = TAG_UNIT;
			if (d <= 1.5 && lit) {
				col = mix(v.color.rgb, vec3(1.0, 0.75, 1.0), 0.4 + 0.5 * pulse);
				tag = TAG_GLOW;
			} else if (d <= 1.5) {
				col = v.color.rgb * 0.25;
			}
			imageStore(color_out, q, vec4(col, tag));
		}
	}
}

// One nest's or den's tick: placed when the CPU asks (while it is gone) and drawn. Neither can be
// hurt; a den crumbles once the CPU flags it empty, throwing its rubble and an ore bit and
// telling the CPU (stats[7]).
void run_nest(uint slot) {
	Agent a = agents[slot];
	if (a.hp <= 0.0) {
		damage[slot] = 0u;
		if (p.frozen != 0u || p.nest_place != slot + 1u || !place_nest(a, slot)) {
			return;
		}
		agents[slot] = a;
		atomicOr(stats[8], 1u << slot);
		stats[9u + slot * 2u] = floatBitsToUint(a.pos.x);
		stats[10u + slot * 2u] = floatBitsToUint(a.pos.y);
	}
	Variant v = variants[a.variant];
	if (p.frozen == 0u && a.dir.x > 0.0 && v.max_hp != a.dir.x) {
		// Its record's max HP changed (dens grow with the waves and the player's power): its HP
		// scales along, keeping the damage it has taken as a share.
		a.hp *= v.max_hp / a.dir.x;
		a.dir.x = v.max_hp;
	}
	if (p.frozen == 0u && is_nest(v)) {
		// A nest is a burrow, an exit of the horde's tunnels underground (user, 2026-12-17): it
		// can't be destroyed, only held. Hits and blasts do nothing.
		damage[slot] = 0u;
	} else if (p.frozen == 0u) {
		// A den can't be hurt either (user, 2026-12-17: its boss is the prize), but a hit or a
		// blast still wakes it (the CPU hears STAT_STRUCTURES_HIT).
		if (damage[slot] > 0u || material_at(a.pos) == M_BLAST) {
			atomicOr(stats[STAT_STRUCTURES_HIT], 1u << slot);
		}
		damage[slot] = 0u;
		if (is_empty_den(v)) {
			// Its horde and boss are out: it crumbles (DenDirector.crumble_seconds after the boss).
			a.hp = 0.0;
		}
		if (a.hp <= 0.0) {
			atomicOr(stats[7], 1u << slot);
			throw_debris(a.pos, M_ORE_BITS, 1u, 40.0, hash3(slot, p.frame, 499u));
			uint worth = uint(v.worth * p.salvage_scale);
			uint pieces = min(worth, MAX_SPILL - 1u);
			for (uint i = 0u; i < pieces; i++) {
				uint amount = worth / pieces + (i < worth % pieces ? 1u : 0u);
				throw_debris(a.pos, M_RUBBLE, amount, 50.0, hash3(slot, p.frame, 500u + i));
			}
		}
		agents[slot] = a;
	}
	if (p.frozen == 0u) {
		atomicOr(stats[STAT_STRUCTURES_OPEN], STAT_OPEN_WRITTEN | (a.hp > 0.0 && structure_open(slot) ? 1u << slot : 0u));
	}
	if (a.hp > 0.0) {
		// Nests and dens can't be hurt (see above), so they stay off the target list: turrets
		// would only waste ammo on them.
		draw_nest(a);
	}
}

// --- Enemy status (user, 2026-12-21; build order step 2) ---------------------------------
// Standing in water wets for WATER_WET_SECONDS (refreshed while in it); fire sets a dry enemy
// burning for BURN_SECONDS after it steps out; wet puts burning out. Burning and poison take HP
// each tick; corroded enemies take CORRODE_TAKEN times the turret damage; chilled ones move at
// CHILL_SPEED, frozen ones not at all (bosses are only chilled). Diggers shrug off poison, as
// they do poison gas.
const float WATER_WET_SECONDS = 1.5;
const float BURN_SECONDS = 2.0;
const float BURN_DPS = 1.0; // Times the enemy's fire factor (fire enemies are immune).
const float POISON_DPS = 0.6;
const float CORRODE_TAKEN = 1.25;
const float CHILL_SPEED = 0.5;
const float PUSH_MAX = 3.0; // Most pixels one tick's push moves an enemy.
// Tints by status, strongest first: frozen, burning, chilled, poisoned, corroded, wet.
const vec3 ST_TINT[ST_COUNT] = vec3[ST_COUNT](vec3(0.3, 0.55, 1.0), vec3(1.0, 0.45, 0.1),
	vec3(0.65, 0.85, 1.0), vec3(0.9, 0.97, 1.0), vec3(0.75, 0.9, 0.2), vec3(0.6, 0.25, 0.8));
const uint ST_DRAW_ORDER[ST_COUNT] = uint[ST_COUNT](ST_FROZEN, ST_BURNING, ST_CHILLED, ST_POISONED, ST_CORRODED, ST_WET);

uint status_word(uint idx, uint k) {
	return agent_status[idx * AGENT_STATUS_WORDS + k];
}
bool has_status(uint idx, uint k) {
	return status_word(idx, k) > 0u;
}
void set_status(uint idx, uint k, uint ticks) {
	uint at = idx * AGENT_STATUS_WORDS + k;
	agent_status[at] = max(agent_status[at], ticks);
}
uint status_ticks(float seconds) {
	return uint(ceil(seconds / max(p.dt, 1e-4)));
}
void clear_status(uint idx) {
	for (uint k = 0u; k < AGENT_STATUS_WORDS; k++) {
		agent_status[idx * AGENT_STATUS_WORDS + k] = 0u;
	}
}

// Spawns a dead agent as [param variant]; false if no spot was found (the closed underground
// world has no outer land or open map edge to fall back on, so it stays dead).
bool respawn(inout Agent a, uint idx, uint variant) {
	uint h = hash3(idx, p.frame, a.seed + 77u);
	// Enemies come from the wave's sites out beyond the cocoon, on unseen ground with a path
	// to the core; failing that, anywhere unseen out there; failing that, at an edge spot with
	// a path (not sealed off by cliffs, water or rock).
	bool placed = false;
	uint home = home_of(variants[variant]);
	if (home > 0u && home - 1u < (p.structure_slots_routes & 0xFFFFu) && agents[home - 1u].hp > 0.0) {
		placed = near_nest(home - 1u, h, a.pos); // A den's horde pours out around it.
	}
	if (!placed && p.spawn_mode == 2u) {
		// Debug sandbox: around a picked spot (any open ground, sealed off or not); a still
		// enemy (a test target) exactly on it.
		float spread = is_still(variants[variant]) ? 0.0 : 8.0;
		for (uint attempt = 0u; attempt < 8u && !placed; attempt++) {
			uint r = hash(h + attempt * 911u);
			vec2 offs = (vec2(rand01(r), rand01(hash(r))) - 0.5) * spread;
			a.pos = clamp(vec2(p.spawn_at_x, p.spawn_at_y) + offs, vec2(0.5), vec2(p.world_size) - 0.5);
			placed = !is_solid(material_at(a.pos));
		}
	}
	bool closed = p.cocoon_size < 0.0;
	if (!placed && p.spawn_mode == 0u) {
		uint count = uint(p.sites.w + 0.5);
		if (count > 0u) {
			// Its site's nest, while it stands; a lost nest's share comes from its direction.
			uint nest = (p.site_nests >> (8u * (idx % count))) & 0xFFu;
			if (nest > 0u && nest_alive(nest - 1u)) {
				placed = near_nest(nest - 1u, h, a.pos);
			}
		}
		for (uint attempt = 0u; attempt < 16u && !placed && !closed; attempt++) {
			uint r = hash(h + attempt * 3571u);
			float angle = rand01(r) * 6.2831853; // Anywhere out there.
			if (count > 0u && attempt < 12u) {
				// Its own site (the wave splits evenly), the arc widening every 3 attempts.
				float spread = SITE_SPREAD * float(1u + attempt / 3u);
				angle = p.sites[idx % count] + (rand01(r) - 0.5) * 2.0 * spread;
			}
			a.pos = ring_point(angle, hash(r + 1u));
			placed = has_path(a.pos) && !seen_at(a.pos);
		}
	}
	for (uint attempt = 0u; attempt < 8u && !placed && !closed; attempt++) {
		a.pos = edge_point(attempt == 0u ? h : hash(h + attempt * 7477u));
		placed = has_path(a.pos);
	}
	if (!placed && closed) {
		return false;
	}
	a.variant = variant;
	a.kind = variants[variant].kind;
	a.hp = variants[variant].max_hp;
	a.dir = vec2(0.0);
	a.seed = h;
	clear_status(idx); // Nothing carries over from the agent that died in this slot.
	return true;
}

// Draws a living agent [param idx]'s pixels (fewer as it loses HP), tinted by its strongest
// status; hidden by fog of war when unseen.
void draw_agent(Agent a, uint idx) {
	uint seen_bit = a.kind == 3u ? 2u : 1u;
	bool seen = (imageLoad(vis, clamp(ivec2(a.pos), ivec2(0), p.world_size - 1)).r & seen_bit) != 0u;
	Variant v = variants[a.variant];
	int s = seen ? int(body_size(v)) : 0;
	ivec2 base = ivec2(a.pos) - ivec2(s / 2);
	float health = clamp(a.hp / v.max_hp, 0.0, 1.0);
	vec3 col = v.color.rgb;
	for (uint i = 0u; i < ST_COUNT; i++) {
		uint k = ST_DRAW_ORDER[i];
		if (has_status(idx, k)) {
			// Burning flickers.
			float flicker = k == ST_BURNING ? 0.35 + 0.3 * rand01(hash3(idx, p.frame / 3u, 61u)) : 0.55;
			col = mix(col, ST_TINT[k], flicker);
			break;
		}
	}
	float tag = a.kind == 3u ? TAG_FLYER : TAG_UNIT;
	for (int y = 0; y < s; y++) {
		for (int x = 0; x < s; x++) {
			ivec2 q = base + ivec2(x, y);
			// Each pixel has a fixed threshold, so a hurt agent loses pixels instead of fading.
			bool keep = s == 1 || rand01(hash(a.seed + uint(y * s + x) * 31u)) <= health + 0.05;
			if (keep && q.x >= 0 && q.y >= 0 && q.x < p.world_size.x && q.y < p.world_size.y) {
				imageStore(color_out, q, vec4(col, tag));
			}
		}
	}
}

void main() {
	uint idx = gl_GlobalInvocationID.x;
	if (idx >= p.active_count) {
		return;
	}
	if (idx < (p.structure_slots_routes & 0xFFFFu)) {
		run_nest(idx);
		return;
	}
	Agent a = agents[idx];
	if (p.frozen != 0u) {
		if (a.hp > 0.0) {
			draw_agent(a, idx);
		}
		return;
	}
	if (a.hp <= 0.0) {
		uint variant = VARIANT_SLOTS;
		if (p.auto_respawn != 0u) {
			// Perf test: a fixed mix of 3 swarm to 1 multipixel (the plain kinds in slots 0 and 1).
			variant = rand01(hash3(idx, p.frame, a.seed + 31u)) < 0.75 ? 0u : 1u;
		} else {
			// Each dead agent takes the next spawn ticket; the ticket number picks the variant
			// slot, so exactly the requested count of each spawns.
			uint ticket = atomicAdd(stats[4], 1u);
			uint upto = 0u;
			for (uint i = 0u; i < VARIANT_SLOTS && variant == VARIANT_SLOTS; i++) {
				upto += spawn_counts[i];
				if (ticket < upto) {
					variant = i;
				}
			}
			if (variant == VARIANT_SLOTS) {
				return; // Stays dead until the wave director asks for more.
			}
		}
		if (!respawn(a, idx, variant)) {
			return;
		}
	}
	bool reached_core = false;
	vec2 center = vec2(p.world_size) * 0.5;
	uint h = hash3(idx, p.frame, a.seed);

	// Status this tick (read before the countdown, so a 1-tick status still acts once).
	uint sbase = idx * AGENT_STATUS_WORDS;
	bool wet = agent_status[sbase + ST_WET] > 0u;
	bool burning = agent_status[sbase + ST_BURNING] > 0u;
	bool chilled = agent_status[sbase + ST_CHILLED] > 0u;
	bool frozen = agent_status[sbase + ST_FROZEN] > 0u;
	bool corroded = agent_status[sbase + ST_CORRODED] > 0u;
	bool poisoned = agent_status[sbase + ST_POISONED] > 0u;
	vec2 push = vec2(float(int(agent_status[sbase + ST_PUSH])), float(int(agent_status[sbase + ST_PUSH + 1u]))) / 1000.0;
	if (wet || burning || chilled || frozen || corroded || poisoned) {
		for (uint k = 0u; k < ST_COUNT; k++) {
			uint left = agent_status[sbase + k];
			agent_status[sbase + k] = left > 0u ? left - 1u : 0u;
		}
	}
	if (push != vec2(0.0)) {
		agent_status[sbase + ST_PUSH] = 0u;
		agent_status[sbase + ST_PUSH + 1u] = 0u;
		// Pushed back (the Sprayer's water): moved where the push points, unless rock, a
		// building or a cliff is there.
		vec2 to = clamp(a.pos + push * min(1.0, PUSH_MAX / length(push)), vec2(0.5), vec2(p.world_size) - 0.5);
		bool open_to = a.kind == 3u ? !rock_at(to) : !blocked_at(to) && !is_cliff(a.pos, to);
		if (open_to) {
			a.pos = to;
		}
	}

	// Turret hits: knock a pixel loose as flying debris. Corroded enemies take more.
	uint taken = damage[idx];
	if (taken > 0u) {
		damage[idx] = 0u;
		float lost = float(taken) / 1000.0 * (corroded ? CORRODE_TAKEN : 1.0);
		a.hp -= lost;
		add_heat(a.pos, lost);
		if (rand01(hash(h + 11u)) < 0.5) {
			throw_debris(a.pos, M_RUBBLE, 1u, 25.0, h + 17u);
		}
	}

	// Steering: head for the cheapest neighboring flow cell. An agent standing in a blocked
	// cell (e.g. against a tunnel wall) still steps back to an open neighbor; it is only
	// stranded (no path) when its whole neighborhood is blocked.
	vec2 want = normalize(center - a.pos);
	bool stranded = false;
	bool sapper = is_sapper(variants[a.variant]);
	if (a.kind == 3u) {
		// Flyers go straight for the core unless bedrock is in the way: then they follow
		// their own field (bedrock is the only thing that blocks it).
		ivec2 f = ivec2(a.pos) / int(p.cell_px);
		float here = fly_at(f);
		float best = here;
		vec2 best_dir = want;
		for (int dy = -1; dy <= 1; dy++) {
			for (int dx = -1; dx <= 1; dx++) {
				if (here < INF_DIST * 0.5 && dx != 0 && dy != 0 && (fly_at(f + ivec2(dx, 0)) >= INF_DIST * 0.5 || fly_at(f + ivec2(0, dy)) >= INF_DIST * 0.5)) {
					continue; // No cutting corners through a wall.
				}
				float d = fly_at(f + ivec2(dx, dy));
				if (d < best) {
					best = d;
					best_dir = normalize(vec2(dx, dy));
				}
			}
		}
		if (best < INF_DIST * 0.5) {
			want = best_dir;
		}
	} else {
		ivec2 f = ivec2(a.pos) / int(p.cell_px);
		uint route = route_of(a, f);
		float best = flow_at(f, sapper, route);
		bool here_open = best < INF_DIST * 0.5; // From a blocked cell any open neighbor will do.
		bool moved = false;
		for (int dy = -1; dy <= 1; dy++) {
			for (int dx = -1; dx <= 1; dx++) {
				if (here_open && dx != 0 && dy != 0 && (flow_at(f + ivec2(dx, 0), sapper, route) >= INF_DIST * 0.5 || flow_at(f + ivec2(0, dy), sapper, route) >= INF_DIST * 0.5)) {
					continue; // No cutting corners through a wall.
				}
				float d = flow_at(f + ivec2(dx, dy), sapper, route);
				if (d < best) {
					best = d;
					want = normalize(vec2(dx, dy));
					moved = true;
				}
			}
		}
		stranded = best >= INF_DIST * 0.5;
		// Only while it has somewhere to go: a stranded or cornered enemy keeps its plain heading.
		if (moved && !sapper) {
			want = wobble(a, want);
		}
	}
	vec2 jitter = vec2(rand01(h), rand01(hash(h))) - 0.5;
	a.dir = normalize(mix(a.dir, want, 0.15) + jitter * 0.3 + vec2(1e-5));

	uint here_m = material_at(a.pos);
	Variant v = variants[a.variant];
	// Water wets a ground enemy; fire sets a dry one burning (it burns on after stepping out);
	// wet puts burning out.
	if (a.kind != 3u && here_m == M_WATER) {
		set_status(idx, ST_WET, status_ticks(WATER_WET_SECONDS));
		wet = true;
	}
	if (wet) {
		agent_status[sbase + ST_BURNING] = 0u;
		burning = false;
	} else if (a.kind != 3u && here_m == M_FIRE && v.color.a > 0.0) {
		set_status(idx, ST_BURNING, status_ticks(BURN_SECONDS));
	}
	float speed = v.speed * p.speed_scale * (1.0 + WOBBLE_SPEED_SPREAD * (rand01(hash(a.seed + 1301u)) * 2.0 - 1.0));
	if (frozen && !is_boss(v)) {
		speed = 0.0;
	} else if (chilled || frozen) {
		speed *= CHILL_SPEED;
	}
	if (a.kind != 3u) {
		speed *= is_liquid(here_m) ? 0.5 : 1.0;
		// Slower uphill, faster downhill.
		float rise = height_at(a.pos + a.dir) - height_at(a.pos);
		speed *= clamp(1.0 - 0.4 * rise, 0.5, 1.3);
	}
	vec2 step_v = a.dir * speed * p.dt;
	vec2 next = clamp(a.pos + step_v, vec2(0.0), vec2(p.world_size) - 0.01);
	uint next_m = material_at(next);
	// Stranded agents (no path from here) may climb cliffs, so none wait forever.
	bool cliff = a.kind != 3u && !stranded && is_cliff(a.pos, next);

	if (a.kind == 3u || (is_boss(v) && next_m != M_CORE)) {
		if (next_m == M_CORE) {
			a.hp = 0.0;
			reached_core = true;
		} else if (!is_opaque(next_m)) {
			a.pos = next; // Flyers pass over walls, buildings and hazards; bosses crush buildings and walls.
		} else {
			// Rock: slide along it.
			vec2 nx = a.pos + vec2(step_v.x, 0.0);
			vec2 ny = a.pos + vec2(0.0, step_v.y);
			if (!rock_at(nx)) {
				a.pos = nx;
			} else if (!rock_at(ny)) {
				a.pos = ny;
			}
		}
		if (is_boss(v)) {
			boss_crush(a.pos, v, h + 41u);
		}
	} else if (next_m == M_CORE) {
		a.hp = 0.0; // Reached the core.
		reached_core = true;
	} else if (!cliff && (!blocked_at(next) || blocked_at(a.pos))) {
		a.pos = next; // Open ground (or it is stuck inside something and walks out).
	} else {
		// Blocked. A building in the way gets bitten (every tick it pushes against it); rock:
		// diggers chew into it. Then everyone slides along the obstacle.
		uint next_b = building_at(next);
		if (next_b != 0u && sapper) {
			sapper_blast(next, v, next_b);
			a.hp = 0.0;
		} else if (next_b != 0u) {
			atomicAdd(building_damage[next_b - 1u], int(v.bite * p.dt * 1000.0));
		}
		// Diggers and acid enemies chew into rock on contact.
		bool digs = a.kind == 2u || element_of(v) == EL_ACID;
		bool chewable = next_m != M_BEDROCK;
		// Dirt chews twice as fast as stone, hard rock at a quarter (rock_ease).
		float chew_chance = digs ? 0.15 * rock_ease(imageLoad(world, ivec2(next)).r) : 0.0;
		bool chew = !cliff && chewable && next_b == 0u && digs && rand01(hash(h + 3u)) < chew_chance;
		if (!chew) {
			vec2 nx = a.pos + vec2(step_v.x, 0.0);
			vec2 ny = a.pos + vec2(0.0, step_v.y);
			if (!blocked_at(nx) && !is_cliff(a.pos, nx)) {
				a.pos = nx;
			} else if (!blocked_at(ny) && !is_cliff(a.pos, ny)) {
				a.pos = ny;
			} else {
				// Wedged (can't even slide): drop the momentum that pushed it into the rock and
				// head where the path points. Only diggers and acid break rock (user,
				// 2026-12-17: the old "slowly chews free" fallback is gone); against a building
				// it just keeps biting.
				a.dir = want;
			}
		}
		if (chew) {
			ivec2 g = ivec2(next);
			uint sh = shade_of(imageLoad(world, g).r);
			// Acid dissolves rock into a little acid (a short-lived trail); others leave rubble.
			uint cell = element_of(v) == EL_ACID ? make_cell(M_ACID, 60u, sh) : make_cell(M_RUBBLE, 0u, sh);
			imageStore(world, g, uvec4(cell));
		}
	}

	// Terrain damage (flyers only take blast damage: fire and poison sit on the ground). Blast
	// and fire near a recent mortar blast earn that mortar XP.
	if (a.kind != 3u || here_m == M_BLAST) {
		float burn = here_m == M_FIRE ? 2.0 * p.dt * v.color.a : (here_m == M_BLAST ? 20.0 * p.dt * v.resist.z : 0.0);
		if (burn > 0.0 && a.hp > 0.0) {
			uint mortar = blast_credit(a.pos);
			if (mortar > 0u) {
				atomicAdd(xp_gain[mortar - 1u], uint(min(burn, a.hp) * 100.0));
			}
		}
		a.hp -= burn;
		add_heat(a.pos, burn);
		if (here_m == M_POISON && a.kind != 2u) a.hp -= 0.8 * p.dt;
	}
	// Burning (off the fire: standing in it already burns) and poison wear HP down.
	float dot_loss = (burning && here_m != M_FIRE ? BURN_DPS * v.color.a : 0.0)
		+ (poisoned && a.kind != 2u ? POISON_DPS : 0.0);
	if (dot_loss > 0.0 && a.hp > 0.0) {
		a.hp -= dot_loss * p.dt;
		add_heat(a.pos, dot_loss * p.dt);
	}
	if (a.hp > 0.0 && element_of(v) == EL_FROST && (p.frame + idx) % CHILL_EVERY == 0u) {
		mark_buildings(a.pos, CHILL_RADIUS + int(body_size(v)), STATUS_CHILL, p.frame + CHILL_HOLD);
	}
	if (reached_core) {
		atomicAdd(stats[0], v.core_damage);
	} else if (a.hp <= 0.0) {
		atomicAdd(stats[1], 1u);
	}
	if (a.hp <= 0.0 && !reached_core && distance(a.pos, center) > p.core_radius + 2.0) {
		// Killed: its rubble (and maybe an ore bit) bursts out as flying debris that lands on
		// the ground as piles (debris.glsl), for transmitters and the core to pick up. The whole
		// worth is split over at most MAX_SPILL pieces, so big kills throw bigger piles.
		uint worth = salvage_of(v, rand01(hash3(idx, p.frame, 9151u)));
		bool essence = carries_essence(v);
		bool drops_ore = !essence && rand01(hash3(idx, p.frame, 6263u)) < v.ore_drop * p.ore_drop_scale;
		if (drops_ore) {
			throw_debris(a.pos, M_ORE_BITS, 1u, 40.0, hash3(idx, p.frame, 499u));
		}
		uint shards = 0u;
		if (essence) {
			// A den boss (user, 2026-12-17): its essence spills as up to ESSENCE_SPILL shards.
			uint units = uint(v.ore_drop + 0.5);
			shards = min(units, ESSENCE_SPILL);
			for (uint i = 0u; i < shards; i++) {
				uint amount = units / shards + (i < units % shards ? 1u : 0u);
				throw_debris(a.pos, M_ESSENCE, amount, 30.0, hash3(idx, p.frame, 800u + i));
			}
		}
		death_burst(a.pos, v, hash3(idx, p.frame, 7717u));
		if (element_of(v) == EL_ELECTRIC) {
			mark_buildings(a.pos, EMP_RADIUS + int(body_size(v)), STATUS_DARK, p.frame + EMP_TICKS);
		}
		uint pieces = min(worth, MAX_SPILL - (drops_ore ? 1u : 0u) - shards);
		for (uint i = 0u; i < pieces; i++) {
			uint amount = worth / pieces + (i < worth % pieces ? 1u : 0u);
			throw_debris(a.pos, M_RUBBLE, amount, 40.0, hash3(idx, p.frame, 500u + i));
		}
	}
	agents[idx] = a;

	if (a.hp > 0.0) {
		atomicAdd(stats[3], 1u);
		uvec2 bin = min(uvec2(a.pos) / p.bin_px, uvec2(p.bins - 1u));
		uint b = bin.y * p.bins + bin.x;
		uint boss_list = p.bins * p.bins;
		if (is_boss(v)) {
			// Bosses get their own list (BOSS_SLOTS), so a crowd around them never hides them.
			uint slot = atomicAdd(bin_counts[boss_list], 1u);
			if (slot < BOSS_SLOTS) {
				bin_counts[boss_list + 1u + slot] = idx;
			}
		} else if (bin_counts[b] < p.bin_cap) {
			// Check before the atomic: in dense lanes thousands of agents share a bin, and
			// atomics on one address serialize. A full bin is skipped with a plain read.
			uint slot = atomicAdd(bin_counts[b], 1u);
			if (slot < p.bin_cap) {
				bin_items[b * p.bin_cap + slot] = idx;
			}
		}

		draw_agent(a, idx);
	}
}
