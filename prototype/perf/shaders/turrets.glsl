#[compute]
#version 450
// Runs every turret: cooldown, targeting through the spatial grid, firing and drawing.
// The pixel horde (docs/pixel_horde_plan.md, phase B; TF_HORDE): turrets also aim at the horde's
// bins (the front stack of each) and every kind hits stacks through horde_hit.glslinc.
// Damage goes into the per-agent damage buffer with atomics (many turrets may hit one agent);
// the agents pass applies it next tick. Mortars drop BLAST into the world, so the material
// sim handles their area damage and terrain destruction.
// High ground: shooting down a tier adds range and damage, shooting up takes it away. Guns
// and railguns need line of sight over the height map; mortars lob over hills; pulses hit
// everything close around them.
#include "common.glslinc"
#include "turret_common.glslinc"

layout(local_size_x = 64) in;
layout(set = 0, binding = 0, r32ui) uniform restrict uimage2D world;
layout(set = 0, binding = 2, rgba8) uniform restrict writeonly image2D color_out;

struct Agent {
	vec2 pos;
	vec2 dir;
	float hp;
	uint kind;
	uint seed;
	uint variant; // Its slot in the variant table.
};
layout(set = 0, binding = 3, std430) restrict readonly buffer Agents {
	Agent agents[];
};
// Enemy variants: each hit is scaled by the target's resist to the turret's damage type.
layout(set = 0, binding = 15, std430) restrict readonly buffer Variants {
	uint spawn_counts[VARIANT_SLOTS];
	Variant variants[];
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
layout(set = 0, binding = 7, std430) restrict buffer Turrets {
	Turret turrets[];
};
layout(set = 0, binding = 8, rg32f) uniform restrict readonly image2D height;
// Fog of war: bit 0 ground visible, bit 1 air visible (see fog_sight.glsl).
layout(set = 0, binding = 9, r32ui) uniform restrict readonly uimage2D vis;
// XP from blast and fire damage per turret slot, in hundredths (credited by the agents pass to
// the mortar whose blast it was); this pass moves it into the turret record.
layout(set = 0, binding = 11, std430) restrict buffer XpGain {
	uint xp_gain[];
};

// Damage enemies did to each building this tick, in thousandths of HP (atomic adds from the
// agents pass); the CPU writes repairs here as negative amounts before the tick. Moved into
// the record's wear and zeroed by this pass.
layout(set = 0, binding = 12, std430) restrict buffer BuildingDamage {
	int building_damage[];
};

// What the CPU reads back every few ticks (GpuWorld._on_ammo_read), packed so it can be copied
// into arrays without decoding turret by turret (2026-12-28). One block after the other for the
// first turret_count slots: vec4(ammo, ore, xp, wear), element charges, seconds left dark.
layout(set = 0, binding = 10, std430) restrict writeonly buffer Report {
	float report[];
};

// Chill and EMP frames per building, written by the agents pass (STATUS_CHILL in common.glslinc).
layout(set = 0, binding = 17, std430) restrict readonly buffer BuildingStatus {
	uint building_status[];
};

// Per-tick counters (see agents.glsl); this pass adds only the rock its rail beams bore
// (rock_cell in common.glslinc).
layout(set = 0, binding = 22, std430) restrict buffer Stats {
	uint stats[];
};

// Mortar blasts this pass fired (read by the agents pass to credit blast and fire damage).
layout(set = 0, binding = 13, std430) restrict buffer Blasts {
	uint blast_head;
	uint blast_pad[7];
	Blast blasts[];
};

// Enemy status (see common.glslinc): hits raise status timers with atomicMax and add pushes.
layout(set = 0, binding = 23, std430) restrict buffer AgentStatus {
	uint agent_status[];
};

layout(push_constant, std430) uniform Params {
	ivec2 world_size;
	uint bins;
	uint bin_px;
	uint bin_cap;
	uint turret_count;
	uint frame;
	float dt;
	uint use_sight; // 0 = turrets see through hills (perf comparison).
	uint frozen; // 1 = the game is paused: only draw the buildings.
	float hazard_scale; // Multiplies fire and acid damage to buildings (grows with the waves).
	float magazine_scale; // Upgrade: every turret holds this many times its magazine field.
	// Combat upgrades, one multiplier per turret kind (gun, rail, mortar, pulse, flame): damage
	// (the mortar: blast radius), fire rate (divides the cooldown) and range.
	float damage_scale[5];
	float rate_scale[5];
	float range_scale[5];
	uint flags; // TF_DIG: idle turrets dig marked rock (off in the perf spiral); TF_BULLETS: guns fire bullets; TF_HORDE: the pixel horde is out.
} p;
#define TF_DIG 1u
#define TF_BULLETS 2u
#define TF_HORDE 4u

// Bullets (prototype, 2026-12-21): with TF_BULLETS a gun puts a bullet in this ring instead of
// hitting at once; bullets.glsl flies it and hits what it meets.
layout(set = 0, binding = 24, std430) restrict buffer Bullets {
	uint bullet_head;
	uint bullet_pad[3];
	Bullet bullets[];
};

#include "hit.glslinc"
#include "rock.glslinc"
#include "horde_common.glslinc"
#include "horde_hit.glslinc"

float height_at(ivec2 q) {
	return imageLoad(height, clamp(q, ivec2(0), p.world_size - 1)).r;
}
bool blocks_sight(ivec2 q) {
	return is_opaque(mat_of(imageLoad(world, clamp(q, ivec2(0), p.world_size - 1)).r));
}
#include "sight.glslinc"

// Damage per second to a building from each burning or acid cell in its footprint (7x7), before
// hazard_scale. Checked every HAZARD_EVERY ticks per building (staggered), to keep it cheap.
const float FIRE_BURN = 0.25;
const float ACID_BURN = 0.1;
const uint HAZARD_EVERY = 4u;
// The same for each cell of gas going off (a wild blast; our own shells spare buildings), at any
// wave: a pocket under a building costs it about 20 HP, half a Riveter (user, 2026-12-29).
const float GAS_BLAST_HURT = 7.0;

// Damage per second from the ground under [param t]'s footprint: x from fire and acid, y from
// gas going off.
vec2 hazard_damage(Turret t) {
	ivec2 c = ivec2(t.pos);
	vec2 burn = vec2(0.0);
	for (int y = -FOOTPRINT_HALF; y <= FOOTPRINT_HALF; y++) {
		for (int x = -FOOTPRINT_HALF; x <= FOOTPRINT_HALF; x++) {
			uint cell = imageLoad(world, clamp(c + ivec2(x, y), ivec2(0), p.world_size - 1)).r;
			uint m = mat_of(cell);
			burn.x += m == M_FIRE ? FIRE_BURN : (m == M_ACID ? ACID_BURN : 0.0);
			burn.y += m == M_BLAST && blast_kind(cell) == BLAST_WILD ? GAS_BLAST_HURT : 0.0;
		}
	}
	return burn;
}

// Reload speed while chilled by a frost enemy, and the looks of chilled and dark buildings.
const float CHILL_RATE = 0.5;
const vec3 FROST_TINT = vec3(0.6, 0.85, 1.0);
const vec3 SPARK_COLOR = vec3(1.0, 1.0, 0.6);

// Sight checks per scan at most: a turret whose candidates are all hidden would otherwise
// ray-march every one of them. Past the cap it gives up and rescans shortly.
const int MAX_SIGHT_CHECKS = 4;

// Seconds an idle turret waits before scanning again (jittered so scans spread across ticks).
const float IDLE_RETRY = 0.1;

// Building icons, 5x5: bit (y * 5 + x) set = glyph pixel in the kind color; the rest of the
// body is a dim fill of that color. Gun: plus barrel; railgun: three rails; mortar: ring and
// dot; pulse: diamond rings; transmitter: X mast; generator: bolt.
// Mirrored from BuildingCatalog.GLYPHS (the UI's icons use the same masks): keep both in sync.
const uint GLYPHS[9] = uint[9](4357252u, 32537631u, 15259182u, 4543812u, 15710404u, 18157905u, 6716620u, 33226062u, 22506965u);

// [param tag] says what drew the pixel (TAG_* in common.glslinc): beams and rings glow.
void plot(ivec2 q, vec3 col, float tag) {
	if (q.x >= 0 && q.y >= 0 && q.x < p.world_size.x && q.y < p.world_size.y) {
		imageStore(color_out, q, vec4(col, tag));
	}
}
void plot(ivec2 q, vec3 col) {
	plot(q, col, TAG_GLOW);
}

void draw_line(vec2 a, vec2 b, vec3 col) {
	int steps = int(ceil(distance(a, b))); // Up, so no step skips a pixel.
	for (int i = 0; i <= steps; i++) {
		plot(ivec2(mix(a, b, float(i) / float(max(steps, 1)))), col);
	}
}

// --- Status and elements: the hit helpers are in hit.glslinc ---------------------------------
// The tint of a turret's center pixel while its shots carry an element (EL_* order).
// A combat shot spends one element charge with its ammo (the shot carried the element).
void spend_element(inout Turret t) {
	if (shot_element != 0u) {
		t.element_shots = max(t.element_shots - 1.0, 0.0);
	}
}

// Railgun penetration (user, 2026-12-18): the beam carries rock power, the shot's damage times
// RAIL_ROCK_POWER, which fades linearly to nothing at the beam's full length. Each rock pixel it
// meets costs the hit points that pixel has left, and every pixel already bored makes the next
// one dearer by RAIL_DISSIPATE (the 3rd costs 2x at 0.5): a beam pierces a few pixels, never a
// long tunnel. When the power left can't break a pixel it wears it with what is left and stops
// there. The same rule holds for combat and dig shots, so how far a shot gets is predictable.
// Bored rock breaks into a pile (ROCK_YIELD). Bedrock stops the beam.
const float RAIL_ROCK_POWER = 6.0;
const float RAIL_DISSIPATE = 0.5;
// Drill ramp (user, 2026-12-21): damage climbs from 1x to DRILL_RAMP_MAX over DRILL_RAMP_TIME
// seconds of holding one target.
const float DRILL_RAMP_TIME = 3.0;
const float DRILL_RAMP_MAX = 4.0;
// The Drill's target field while it drills rock rather than an enemy.
const uint DRILL_ROCK = 0xFFFFFFFFu;

// The Drill's beam starts this far from its center, so it doesn't cover the building's icon.
const float BEAM_START = 3.0;

// Remembers where turret [param t]'s beam ends ([param offset] from its center; zero = no beam)
// until its next pulse.
void set_beam(inout Turret t, vec2 offset) {
	t.beam_x = offset.x;
	t.beam_y = offset.y;
}

// Draws the Drill's beam, whiter as it ramps up. Runs every tick, not only on the pulses
// (10 a second), so the beam stays lit (user, 2026-12-28, #28).
void draw_beam(Turret t) {
	vec2 beam = vec2(t.beam_x, t.beam_y);
	float len = length(beam);
	if (len < BEAM_START) {
		return;
	}
	float held = clamp(t.ramp / DRILL_RAMP_TIME, 0.0, 1.0);
	draw_line(t.pos + beam / len * BEAM_START, t.pos + beam, mix(vec3(0.3, 0.75, 1.0), vec3(1.0, 1.0, 0.85), held));
}

// Walks the railgun beam from [param from] (eye height [param eye]) toward [param target]
// (aim height [param aim]) for up to [param max_len] px and returns where it stops. Up to the
// target it follows the sight line; past it the beam runs level at the aim height, so on flat
// ground it reaches full range. Ground rising above the beam (a ledge) stops it; rock uses up
// the rock power of a shot of [param damage] (see RAIL_ROCK_POWER).
// With [param marked_only] (a dig shot) the beam also stops at the first rock that isn't marked;
// dig shots pass the dig_ceiling as both heights, so only ground above that stops them.
float rail_beam(vec2 from, float eye, vec2 target, float aim, float max_len, float damage, bool marked_only) {
	float power = damage * RAIL_ROCK_POWER;
	float len = distance(from, target);
	vec2 dir = (target - from) / max(len, 1e-3);
	float slope = len < 1.0 ? 0.0 : (aim - eye) / len;
	float spent = 0.0;
	float bored = 0.0; // Rock pixels the beam has gone through.
	int steps = int(max_len);
	for (int i = 1; i <= steps; i++) {
		float s = float(i);
		ivec2 q = ivec2(from + dir * s);
		if (any(lessThan(q, ivec2(0))) || any(greaterThanEqual(q, p.world_size))) {
			return s - 1.0;
		}
		float beam_h = s < len ? eye + slope * s : aim;
		if (height_at(q) > beam_h) {
			return s - 1.0;
		}
		uint c = imageLoad(world, q).r;
		uint m = mat_of(c);
		if (m == M_BEDROCK) {
			return s - 1.0;
		}
		if (is_wearable(m)) {
			if (marked_only && !is_marked(c)) {
				return s - 1.0;
			}
			float dearer = 1.0 + RAIL_DISSIPATE * bored;
			float left = power * (1.0 - s / max_len) - spent;
			float need = rock_hp_left(c) * dearer;
			if (left < need) {
				wear_rock(q, c, left / dearer); // What is left only wears it.
				return s - 1.0;
			}
			wear_rock(q, c, rock_hp_left(c) + 0.01);
			spent += need;
			bored += 1.0;
		}
	}
	return max_len;
}

// The Sprayer (kind T_FLAME; user, 2026-12-21) shares the flame's cone. Its plain spray is
// water: a little damage to every ground enemy in the cone, and the open ground under some of
// them, plus a few spots in the cone, gets wet. Sprayed water carries a life count and dries up
// in about 3 s (WATER_DECAY in world_step.glsl); map water has life 0 and stays. Water on fire
// puts it out (world_step). Every enemy hit gets wet for SPRAY_WET_SECONDS and is pushed away
// from the nozzle by SPRAY_PUSH px a hit, less for big bodies; bosses aren't pushed (step 2).
const uint SPRAY_WATER_LIFE = 30u;
const float SPRAY_WET_SECONDS = 3.0;
const float SPRAY_PUSH = 1.5;
const float SPRAY_WET = 0.5; // Chance per enemy hit that the ground under it gets wet.
const int SPRAY_SPOTS = 2; // Extra wet spots in the cone per shot.

// Flame (kept for the Fire ammo, build order step 3; unused until then): the cone's half angle
// (cosine), the life of the fire it leaves (bursts above LONG_FIRE burn down at half speed:
// about 2 s), the chance per enemy hit that the ground under it lights, and how close to its own
// body it never lights (its 7x7 footprint and a bit).
const float FLAME_CONE_COS = 0.94; // ~20 degrees either side.
const uint FLAME_FIRE_LIFE = 130u;
const float FLAME_IGNITE = 0.5;
const float FLAME_SAFE = 4.5;

// Wets open ground (or fire) at [param at], never right by the Sprayer itself; refreshes
// sprayed water already there, never touches map water.
void wet(vec2 at, vec2 from, uint h, float chance) {
	ivec2 g = ivec2(at);
	if (distance(at, from) < FLAME_SAFE || rand01(h) > chance || any(lessThan(g, ivec2(0)))
			|| any(greaterThanEqual(g, p.world_size))) {
		return;
	}
	uint c = imageLoad(world, g).r;
	uint m = mat_of(c);
	uint life = life_of(c);
	if (m == M_EMPTY || m == M_SMOKE || m == M_FIRE || (m == M_WATER && life > 0u && life < SPRAY_WATER_LIFE)) {
		imageStore(world, g, uvec4(make_cell(M_WATER, SPRAY_WATER_LIFE, shade_of(c))));
	}
}

// Fire damage: like standing in fire, scaled by the enemy's fire factor (color.a).
float hit_fire(uint agent_index, float amount, float hp) {
	float dealt = amount * variants[agents[agent_index].variant].color.a;
	atomicAdd(damage[agent_index], uint(dealt * 1000.0));
	return clamp(hp, 0.0, dealt);
}

// Lights the open ground under an enemy the flame hit (never right by the flame itself).
void ignite(vec2 at, vec2 from, uint h) {
	ivec2 g = ivec2(at);
	if (distance(at, from) < FLAME_SAFE || rand01(h) > FLAME_IGNITE || any(lessThan(g, ivec2(0)))
			|| any(greaterThanEqual(g, p.world_size))) {
		return;
	}
	uint c = imageLoad(world, g).r;
	uint m = mat_of(c);
	if (m == M_EMPTY || m == M_SMOKE || m == M_GRASS || m == M_BRUSH || (m == M_FIRE && life_of(c) < FLAME_FIRE_LIFE)) {
		imageStore(world, g, uvec4(make_cell(M_FIRE, FLAME_FIRE_LIFE, shade_of(c))));
	}
}

// Turrets only shoot what someone can see: ground agents need visible ground, flyers
// visible air.
bool visible_at(vec2 q, uint kind) {
	uint bit = kind == 3u ? 2u : 1u;
	return (imageLoad(vis, clamp(ivec2(q), ivec2(0), p.world_size - 1)).r & bit) != 0u;
}
bool visible(Agent a) {
	return visible_at(a.pos, a.kind);
}

bool targetable(Agent a, Turret t) {
	return a.hp > 0.0 && ((t.whitelist >> a.kind) & 1u) != 0u && visible(a);
}

float target_lift(Agent a) {
	return a.kind == 3u ? FLYER_HEIGHT : TARGET_HEIGHT;
}

// Bosses aren't in the bins: they sit on their own list after the bin counts (BOSS_SLOTS).
uint boss_count() {
	return min(bin_counts[p.bins * p.bins], BOSS_SLOTS);
}
uint boss_at(uint i) {
	return bin_counts[p.bins * p.bins + 1u + i];
}
// How far inside an agent's body its edge is: bosses are in range once their edge is.
float body_reach(Agent a) {
	return 0.5 * float(body_size(variants[a.variant]));
}

// Radians either side of the aim a bullet may stray.
const float BULLET_SPREAD = 0.04;
// Turret [param idx] at [param from] fires a bullet at agent [param target]: aimed where the
// target will be when the bullet arrives if it keeps its heading and speed (statuses and
// slopes aren't counted, so a slowed or turning enemy may be missed), with a little spread.
// It flies a bit past [param reach], then drops. Returns the direction it flies.
vec2 fire_bullet_at(uint idx, vec2 from, vec2 aim, float amount, float reach, uint h) {
	vec2 d = normalize(aim - from + vec2(1e-5));
	float ang = (rand01(hash(h + 17u)) * 2.0 - 1.0) * BULLET_SPREAD;
	d = vec2(d.x * cos(ang) - d.y * sin(ang), d.x * sin(ang) + d.y * cos(ang));
	// Full power to a little past the reach, then the fade (bullet_power).
	uint life = uint(ceil(reach * 1.1 / (BULLET_SPEED * max(p.dt, 1e-4)))) + bullet_fade_ticks(p.dt);
	uint slot = atomicAdd(bullet_head, 1u) % BULLET_SLOTS;
	bullets[slot] = Bullet(from + d * 2.5, d * BULLET_SPEED, amount, life, idx, shot_element);
	return d;
}
vec2 fire_bullet(uint idx, vec2 from, uint target, float amount, float reach, uint h) {
	Agent a = agents[target];
	Variant v = variants[a.variant];
	// Nests and dens keep other things in dir; still enemies don't move.
	bool moves = !is_nest(v) && !is_den(v) && ((v.size >> 16) & VF_STILL) == 0u;
	vec2 lead = moves ? a.dir * v.speed * (distance(a.pos, from) / BULLET_SPEED) : vec2(0.0);
	return fire_bullet_at(idx, from, a.pos + lead, amount, reach, h);
}

// One candidate for a turret's target: replaces the best so far if it's targetable, in range
// at its tier, better by the turret's rule (closest or strongest) and, when needed, in sight.
// [param edge] is subtracted from its distance (a boss's half body).
void consider(uint ai, Turret t, float edge, float reach, float own_h, bool needs_sight,
		inout uint best, inout float best_dist, inout float best_hp, inout float best_factor, inout int sight_checks) {
	Agent a = agents[ai];
	vec2 d = a.pos - t.pos;
	float dist_sq = dot(d, d);
	// A big body (a boss) is seen and in range by its near edge, not only its center: it sticks
	// out of a tunnel well before its center does.
	vec2 near_edge = a.pos;
	if (edge > 0.0) {
		float center_dist = sqrt(dist_sq);
		float dist = max(center_dist - edge, 0.0);
		dist_sq = dist * dist;
		near_edge = a.pos - d / max(center_dist, 1e-3) * min(edge, center_dist);
	}
	if (dist_sq > reach * reach || a.hp <= 0.0 || ((t.whitelist >> a.kind) & 1u) == 0u
			|| !(visible(a) || (edge > 0.0 && visible_at(near_edge, a.kind)))) {
		return;
	}
	bool better = t.mode == 0u
		? dist_sq < best_dist
		: (a.hp > best_hp || (a.hp == best_hp && dist_sq < best_dist));
	if (!better) {
		return;
	}
	float factor = high_ground_factor(own_h, height_at(ivec2(a.pos)));
	if (dist_sq > t.range * t.range * factor * factor) {
		return;
	}
	if (needs_sight) {
		if (sight_checks >= MAX_SIGHT_CHECKS) {
			return;
		}
		sight_checks++;
		if (!can_see(t.pos, a.pos, target_lift(a))
				&& (edge <= 0.0 || !can_see(t.pos, near_edge, target_lift(a)))) {
			return;
		}
	}
	best = ai;
	best_dist = dist_sq;
	best_hp = a.hp;
	best_factor = factor;
}

// --- The pixel horde (phase B) -----------------------------------------------------------
// The Drill's target field while it holds its beam on the horde (its ramp builds on any stack).
const uint HORDE_TARGET = 0xFFFFFFFEu;
// Share of horde pixels a Sprayer's cone hits that wets (or lights) the ground under them.
const float HORDE_SPRAY_GROUND = 0.15;
// Phase C: pushes stamped on the ground (horde_hit.glslinc; horde.glsl moves the stacks). The
// Sprayer's water pushes every stack in its cone away from the nozzle until its next shot; the
// Charge's blast stamps a shockwave SHOCK_SCALE times its radius, outward, for SHOCK_TICKS: a
// hole opens there, the crowd piles at its edge and the flow field fills it again afterwards.
const uint SPRAY_PUSH_TICKS = 15u;
const float SHOCK_SCALE = 4.0;
const uint SHOCK_TICKS = 15u;

// Turret [param t] reaches [param layer] at all: the ground always (every turret kind hits ground
// stacks, phase B, whatever its whitelist), the air with the whitelist's flyer bit (the Sprayer
// can't), never underground.
bool horde_reaches(Turret t, uint layer) {
	return layer == HL_GROUND || (layer == HL_AIR && ((t.whitelist >> 3u) & 1u) != 0u);
}

// Turret [param t] may shoot the stack on pixel [param q] of [param layer]: a layer it reaches,
// and seen there (the air by fog bit 1, the ground by bit 0).
bool horde_can_hit(Turret t, ivec2 q, uint layer) {
	if (!horde_reaches(t, layer)) {
		return false;
	}
	uint seen = imageLoad(vis, clamp(q, ivec2(0), p.world_size - 1)).r;
	return (seen & (layer == HL_AIR ? 2u : 1u)) != 0u;
}

// The closest horde front in reach of turret [param t]: each bin's front stack (the one nearest
// the core) is a candidate, checked like an agent (range at its tier, seen, in sight). Only
// candidates closer than [param best_dist] count. True when one was found: [param at] is that
// pixel's center, [param layer] its layer (ground or air), [param factor] its high-ground factor,
// [param best_dist] its squared distance.
bool find_horde(Turret t, float reach, float own_h, bool needs_sight, inout float best_dist,
		inout int sight_checks, out vec2 at, out uint layer, out float factor) {
	bool found = false;
	at = vec2(0.0);
	layer = HL_GROUND;
	factor = 1.0;
	uint side = horde_bins_side(p.world_size);
	ivec2 lo = clamp(ivec2(t.pos - reach) / int(HORDE_BIN), ivec2(0), ivec2(int(side) - 1));
	ivec2 hi = clamp(ivec2(t.pos + reach) / int(HORDE_BIN), ivec2(0), ivec2(int(side) - 1));
	for (uint l = HL_GROUND; l <= HL_AIR; l++) {
		if (!horde_reaches(t, l)) {
			continue;
		}
		for (int by = lo.y; by <= hi.y; by++) {
			for (int bx = lo.x; bx <= hi.x; bx++) {
				vec2 front;
				if (horde_bin(l, uint(by) * side + uint(bx), side, front) == 0u) {
					continue;
				}
				vec2 d = front - t.pos;
				float dist_sq = dot(d, d);
				if (dist_sq >= best_dist || dist_sq > reach * reach || !horde_can_hit(t, ivec2(front), l)) {
					continue;
				}
				float f = high_ground_factor(own_h, height_at(ivec2(front)));
				if (dist_sq > t.range * t.range * f * f) {
					continue;
				}
				if (needs_sight) {
					if (sight_checks >= MAX_SIGHT_CHECKS) {
						continue;
					}
					sight_checks++;
					if (!can_see(t.pos, front, l == HL_AIR ? FLYER_HEIGHT : TARGET_HEIGHT)) {
						continue;
					}
				}
				found = true;
				at = front;
				layer = l;
				factor = f;
				best_dist = dist_sq;
			}
		}
	}
	return found;
}

// True when any horde bin within [param reach] of [param at] holds enemies, on the ground or in
// the air.
bool horde_near(vec2 at, float reach) {
	uint side = horde_bins_side(p.world_size);
	ivec2 lo = clamp(ivec2(at - reach) / int(HORDE_BIN), ivec2(0), ivec2(int(side) - 1));
	ivec2 hi = clamp(ivec2(at + reach) / int(HORDE_BIN), ivec2(0), ivec2(int(side) - 1));
	for (uint l = HL_GROUND; l <= HL_AIR; l++) {
		uint base = horde_bins_base(p.world_size, l);
		for (int by = lo.y; by <= hi.y; by++) {
			for (int bx = lo.x; bx <= hi.x; bx++) {
				if (horde_bins[base + uint(by) * side + uint(bx)] > 0u) {
					return true;
				}
			}
		}
	}
	return false;
}

// The Drill's beam from [param from] to [param to] hits every stack on its line (pierce), the
// top enemy of each, on the ground and, when turret [param t] reaches it, in the air. Returns the
// XP it earns.
float horde_beam(Turret t, vec2 from, vec2 to, float damage) {
	bool air = horde_reaches(t, HL_AIR);
	float xp = 0.0;
	int steps = int(distance(from, to));
	vec2 dir = normalize(to - from + vec2(1e-5));
	ivec2 last = ivec2(-1);
	for (int s = 1; s <= steps; s++) {
		ivec2 q = ivec2(from + dir * float(s));
		if (q != last) {
			xp += horde_hit(q, HL_GROUND, damage, DT_PIERCE, false);
			if (air) {
				xp += horde_hit(q, HL_AIR, damage, DT_PIERCE, false);
			}
			last = q;
		}
	}
	return xp;
}

// --- Digging (user, 2026-12-18) ----------------------------------------------------------
// A turret with no enemy to shoot digs the rock the player marked, each kind its own way: the
// gun chips one pixel, the railgun bores a line, the mortar's shell cracks an area of the face,
// the pulse cracks every exposed marked pixel around it; the flame doesn't dig. A dig shot costs
// a shot of ammo like any other. Only the exposed face is hit: what a sight line from the
// turret reaches first. Broken rock drops a pile (see ROCK_YIELD) for transmitters to pick up.
// Rays per idle scan: the first along the last direction that found rock (the record's ore
// field, which turrets don't otherwise use), the rest at random angles.
const int DIG_RAYS = 4;
const float DIG_JITTER = 0.15; // Radians either side of the remembered direction.
// A mortar shell's damage to each marked rock pixel within its blast radius of the impact.
const float MORTAR_ROCK_DAMAGE = 3.0;
const vec3 DIG_SPARK = vec3(1.0, 0.8, 0.45);

// Hits rock cell [param q] for [param amount] damage if it is marked stone or ore (wear_rock).
// True when it broke.
bool hit_rock(ivec2 q, float amount) {
	uint c = imageLoad(world, q).r;
	return is_marked(c) && wear_rock(q, c, amount);
}

// Walks a line from [param from] at [param ang] for up to [param reach] px. True when the first
// rock it meets is marked: [param face] is that pixel and [param before] the last open point in
// front of it. Unmarked rock, or ground above [param ceiling] (dig_ceiling): false.
bool dig_ray(vec2 from, float ceiling, float ang, float reach, out ivec2 face, out vec2 before) {
	vec2 dir = vec2(cos(ang), sin(ang));
	before = from;
	face = ivec2(-1);
	for (int i = 1; i <= int(reach); i++) {
		vec2 at = from + dir * float(i);
		ivec2 q = ivec2(at);
		if (any(lessThan(q, ivec2(0))) || any(greaterThanEqual(q, p.world_size))) {
			return false;
		}
		if (height_at(q) > ceiling) {
			return false;
		}
		uint c = imageLoad(world, q).r;
		if (is_opaque(mat_of(c)) || mat_of(c) == M_WOOD) {
			face = q;
			return mat_of(c) != M_BEDROCK && is_marked(c);
		}
		before = at;
	}
	return false;
}

// True when rock pixel [param q] touches open ground on a side (part of the face).
bool exposed(ivec2 q) {
	const ivec2 SIDES[4] = ivec2[4](ivec2(1, 0), ivec2(-1, 0), ivec2(0, 1), ivec2(0, -1));
	for (int k = 0; k < 4; k++) {
		ivec2 n = clamp(q + SIDES[k], ivec2(0), p.world_size - 1);
		if (!is_solid(mat_of(imageLoad(world, n).r))) {
			return true;
		}
	}
	return false;
}

// Between two pulses the Drill's beam stays lit and follows the enemy it holds; it goes out at
// once when that enemy is dead. (On the horde and on rock the next pulse decides.)
void hold_beam(inout Turret t) {
	if (t.target == 0u) {
		set_beam(t, vec2(0.0));
	} else if (t.target != DRILL_ROCK && t.target != HORDE_TARGET) {
		Agent a = agents[t.target - 1u];
		float len = length(vec2(t.beam_x, t.beam_y));
		set_beam(t, a.hp > 0.0 ? normalize(a.pos - t.pos + vec2(1e-5)) * len : vec2(0.0));
	}
	draw_beam(t);
}

// The pulse's dig: cracks every exposed marked rock pixel within its range, up to its
// dig_ceiling from ground height [param own_h]. True if any.
bool pulse_dig(Turret t, float own_h, float damage) {
	float ceiling = dig_ceiling(own_h);
	int r = int(t.range);
	ivec2 c = ivec2(t.pos);
	bool any_hit = false;
	for (int y = -r; y <= r; y++) {
		for (int x = -r; x <= r; x++) {
			ivec2 q = c + ivec2(x, y);
			if (x * x + y * y > r * r || any(lessThan(q, ivec2(0))) || any(greaterThanEqual(q, p.world_size))) {
				continue;
			}
			uint cell = imageLoad(world, q).r;
			uint m = mat_of(cell);
			if (is_wearable(m) && is_marked(cell) && height_at(q) <= ceiling && exposed(q)) {
				hit_rock(q, damage);
				any_hit = true;
			}
		}
	}
	return any_hit;
}

// An idle Riveter, Drill, Charge or Sprayer looks for a marked face in range and shoots it.
// True if it fired (the caller spends the shot and starts the cooldown). The Sprayer's water
// chips the face like a weak Riveter shot (DESIGN.md: it digs, but it isn't a digging tool).
bool dig_shot(inout Turret t, uint idx, float own_h, float damage_scale, float cooldown) {
	float ceiling = dig_ceiling(own_h);
	ivec2 face;
	vec2 before;
	float ang = 0.0;
	bool found = false;
	for (int k = 0; k < DIG_RAYS && !found; k++) {
		uint hk = hash3(idx, p.frame, uint(k) + 4441u);
		ang = k == 0 ? t.ore + (rand01(hk) - 0.5) * 2.0 * DIG_JITTER : rand01(hk) * 6.2831853;
		found = dig_ray(t.pos, ceiling, ang, t.range, face, before);
	}
	if (!found) {
		return false;
	}
	t.ore = mod(ang, 6.2831853); // Kept positive: the ore field is clamped at 0 each tick.
	vec2 target = vec2(face) + 0.5;
	if (t.kind == T_GUN) {
		hit_rock(face, T_DAMAGE[T_GUN] * damage_scale);
		draw_line(t.pos, target, vec3(1.0, 0.95, 0.6));
		plot(face, DIG_SPARK);
	} else if (t.kind == T_FLAME) {
		hit_rock(face, T_DAMAGE[T_FLAME] * damage_scale);
		draw_line(t.pos, target, vec3(0.55, 0.8, 1.0));
	} else if (t.kind == T_RAIL) {
		// The Drill ramps while it keeps drilling rock, as it does on one enemy.
		t.ramp = t.target == DRILL_ROCK ? t.ramp + cooldown : 0.0;
		t.target = DRILL_ROCK;
		float held = clamp(t.ramp / DRILL_RAMP_TIME, 0.0, 1.0);
		float pulse = T_DAMAGE[T_RAIL] * damage_scale * (1.0 + (DRILL_RAMP_MAX - 1.0) * held);
		float beam = rail_beam(t.pos, ceiling, target, ceiling, t.range, pulse, true);
		set_beam(t, normalize(target - t.pos) * beam);
		draw_beam(t);
	} else if (t.kind == T_MORTAR) {
		// The shell lands on the face: every marked rock pixel within the blast radius cracks.
		float blast_r = 2.24 * damage_scale;
		int br = int(ceil(blast_r));
		ivec2 g0 = ivec2(before);
		for (int y = -br; y <= br; y++) {
			for (int x = -br; x <= br; x++) {
				ivec2 g = g0 + ivec2(x, y);
				if (float(x * x + y * y) > blast_r * blast_r || any(lessThan(g, ivec2(0)))
						|| any(greaterThanEqual(g, p.world_size)) || height_at(g) > ceiling) {
					continue;
				}
				hit_rock(g, MORTAR_ROCK_DAMAGE * damage_scale);
				if (rand01(hash3(idx, p.frame, uint(y * 17 + x) + 991u)) < 0.4) {
					plot(g, DIG_SPARK);
				}
			}
		}
	}
	return true;
}

void write_report(uint idx, vec4 levels, float charges, float dark_seconds) {
	for (uint i = 0u; i < 4u; i++) {
		report[idx * 4u + i] = levels[i];
	}
	report[p.turret_count * 4u + idx] = charges;
	report[p.turret_count * 5u + idx] = dark_seconds;
}

// Writes the turret back, and what the CPU wants to know of it.
void store(uint idx, Turret t) {
	turrets[idx] = t;
	uint until = building_status[idx * 2u + STATUS_DARK];
	write_report(idx, vec4(t.ammo, t.ore, t.xp, t.wear), t.element_shots,
		until > p.frame ? float(until - p.frame) * p.dt : 0.0);
}

void main() {
	uint idx = gl_GlobalInvocationID.x;
	if (idx >= p.turret_count) {
		return;
	}
	Turret t = turrets[idx];
	if (t.kind == T_NONE) {
		write_report(idx, vec4(0.0), 0.0, 0.0);
		building_damage[idx] = 0; // Bites that landed as it went don't carry over to the next one.
		return; // Empty slot: the turret was sold.
	}
	// Frost nearby: the turret reloads at half speed. EMP: it goes dark for a few seconds.
	bool chilled = building_status[idx * 2u + STATUS_CHILL] > p.frame;
	bool dark = building_status[idx * 2u + STATUS_DARK] > p.frame;
	t.timer -= p.dt * (chilled ? CHILL_RATE : 1.0);
	// Ammo delivered by the network arrives here (the CPU wrote it before this tick).
	// Transmitters only ever get shipments taken out, and their store can be upgraded past the
	// magazine field (extract.glsl caps it), so only turrets clamp to the magazine.
	float cap = t.kind >= T_UTILITY ? 1e9 : t.magazine * p.magazine_scale;
	t.ammo = clamp(t.ammo + t.ammo_add, 0.0, cap);
	// XP a mortar earned from its blasts and their fire (credited by the agents pass).
	if (p.frozen == 0u && t.kind < T_UTILITY) {
		t.xp += float(atomicExchange(xp_gain[idx], 0u)) / 100.0;
	}
	// The second store: a transmitter's ore (a turret's dig direction, never added to).
	t.ore = max(t.ore + t.ore_add, 0.0);
	t.ammo_add = 0.0;
	t.ore_add = 0.0;
	// Element charges a refinery sent (the CPU wrote them before this tick).
	t.element_shots = max(t.element_shots + t.element_add, 0.0);
	t.element_add = 0.0;
	// Bites from enemies and repairs from the CPU.
	if (p.frozen == 0u) {
		int bitten = atomicExchange(building_damage[idx], 0);
		t.wear = clamp(t.wear + float(bitten) / 1000.0, 0.0, t.max_hp);
		// Fire, acid and exploding gas on the ground under it.
		if (t.max_hp > 0.0 && (p.frame + idx) % HAZARD_EVERY == 0u) {
			vec2 burn = hazard_damage(t) * p.dt * float(HAZARD_EVERY);
			t.wear = min(t.wear + burn.x * p.hazard_scale + burn.y, t.max_hp);
		}
	}
	bool wrecked = is_wrecked(t);
	bool empty = t.kind < T_UTILITY && t.ammo < 1.0;
	// Shots carry the element only while charges last; then they are plain.
	shot_element = t.element_shots > 0.0 && t.kind < T_UTILITY ? t.element : 0u;

	// Body: the kind's 5x5 icon (see GLYPHS); the center turns red when out of ammo. A wrecked
	// building goes dark until the CPU turns it into a ruin.
	ivec2 c = ivec2(t.pos);
	// Chilled buildings frost over; dark ones dim, with sparks crawling over them.
	vec3 color = T_COLOR[t.kind] * (wrecked ? 0.3 : (dark ? 0.35 : 1.0));
	if (chilled && !wrecked) {
		color = mix(color, FROST_TINT, 0.55);
	}
	for (int y = 0; y < 5; y++) {
		for (int x = 0; x < 5; x++) {
			bool glyph = (GLYPHS[t.kind] & (1u << uint(y * 5 + x))) != 0u;
			vec3 col = glyph ? color : color * 0.3;
			if (dark && !wrecked && rand01(hash3(idx, p.frame / 4u, uint(y * 5 + x))) < 0.12) {
				col = SPARK_COLOR;
			}
			if (x == 2 && y == 2 && empty) {
				col = vec3(0.9, 0.15, 0.1);
			} else if (x == 2 && y == 2 && shot_element != 0u && !wrecked) {
				col = ELEMENT_TINT[min(shot_element, 5u)];
			}
			plot(c + ivec2(x - 2, y - 2), col, TAG_BUILDING);
		}
	}
	if (t.kind == T_RAIL) {
		if (empty || wrecked || dark) {
			set_beam(t, vec2(0.0));
		} else if (t.timer > 0.0 || p.frozen != 0u) {
			hold_beam(t); // A tick that fires draws its new beam below instead.
		}
	}
	if (t.timer > 0.0 || t.kind >= T_UTILITY || empty || wrecked || dark || p.frozen != 0u) {
		store(idx, t); // Cooling down, a utility building (never fires), out of ammo, wrecked, dark or paused.
		return;
	}

	int bin_px = int(p.bin_px);
	t.range *= p.range_scale[t.kind]; // Only for this pass: the stored range stays the base.
	uint level = level_of(t.xp);
	float damage_scale = p.damage_scale[t.kind] * (1.0 + LEVEL_DAMAGE * float(level));
	float cooldown = T_COOLDOWN[t.kind] / (p.rate_scale[t.kind] * (1.0 + LEVEL_RATE * float(level)));
	// Pulses ignore high ground; shooters may reach further from a hill.
	float reach = t.kind == T_PULSE ? t.range : t.range * MAX_HIGH_GROUND;
	ivec2 lo = clamp(ivec2(t.pos - reach) / bin_px, ivec2(0), ivec2(int(p.bins) - 1));
	ivec2 hi = clamp(ivec2(t.pos + reach) / bin_px, ivec2(0), ivec2(int(p.bins) - 1));
	float range_sq = t.range * t.range;
	float own_h = height_at(ivec2(t.pos));
	bool needs_sight = t.kind != T_MORTAR && p.use_sight != 0u;
	uint h = hash3(idx, p.frame, 999u);

	if (t.kind == T_PULSE) {
		uint hits = 0u;
		for (int by = lo.y; by <= hi.y; by++) {
			for (int bx = lo.x; bx <= hi.x; bx++) {
				uint b = uint(by) * p.bins + uint(bx);
				uint n = min(bin_counts[b], p.bin_cap);
				for (uint i = 0u; i < n; i++) {
					uint ai = bin_items[b * p.bin_cap + i];
					Agent a = agents[ai];
					vec2 d = a.pos - t.pos;
					if (targetable(a, t) && dot(d, d) <= range_sq) {
						t.xp += hit(ai, T_DAMAGE[T_PULSE] * damage_scale, DT_AREA, a.hp);
						hits++;
					}
				}
			}
		}
		for (uint i = 0u; i < boss_count(); i++) {
			uint ai = boss_at(i);
			Agent a = agents[ai];
			if (targetable(a, t) && distance(a.pos, t.pos) - body_reach(a) <= t.range) {
				t.xp += hit(ai, T_DAMAGE[T_PULSE] * damage_scale, DT_AREA, a.hp);
				hits++;
			}
		}
		// The horde: every stack in the ring takes the pulse, every enemy in it.
		if ((p.flags & TF_HORDE) != 0u && horde_near(t.pos, t.range)) {
			int r = int(t.range);
			ivec2 pc = ivec2(t.pos);
			for (uint l = HL_GROUND; l <= HL_AIR; l++) {
				for (int y = -r; y <= r; y++) {
					for (int x = -r; x <= r; x++) {
						ivec2 q = pc + ivec2(x, y);
						if (x * x + y * y > r * r || count_of(horde_cell_at(q, l)) == 0u || !horde_can_hit(t, q, l)) {
							continue;
						}
						t.xp += horde_hit(q, l, T_DAMAGE[T_PULSE] * damage_scale, DT_AREA, true);
						hits++;
					}
				}
			}
		}
		// No one in range: crack marked rock around it, or wait a moment before scanning again
		// (idle scans dominate the cost).
		bool dug = hits == 0u && (p.flags & TF_DIG) != 0u && pulse_dig(t, own_h, T_DAMAGE[T_PULSE] * damage_scale);
		t.timer = hits > 0u || dug ? cooldown : IDLE_RETRY * (0.75 + 0.5 * rand01(h));
		if (hits > 0u) {
			spend_element(t);
		}
		if (hits > 0u || dug) {
			t.ammo -= 1.0;
			for (int k = 0; k < 16; k++) {
				float ang = float(k) * 0.3927;
				plot(ivec2(t.pos + t.range * vec2(cos(ang), sin(ang))), T_COLOR[T_PULSE]);
			}
		}
		t.range = turrets[idx].range; // Keep the base range stored.
		store(idx, t);
		return;
	}

	// Pick a target by rule: closest, or strongest (ties go to the closer one). Range depends
	// on the target's tier, and sight is checked only for a candidate that would be the new
	// best, so most agents cost one distance test.
	uint best = 0xFFFFFFFFu;
	float best_dist = 1e30;
	float best_hp = -1.0;
	float best_factor = 1.0;
	int sight_checks = 0;
	// The Drill keeps its beam on the target it holds while that one stays alive, in reach and
	// seen (its ramp builds on it); only then does it look for another.
	if (t.kind == T_RAIL && t.target != 0u && t.target != DRILL_ROCK && t.target != HORDE_TARGET) {
		uint ai = t.target - 1u;
		consider(ai, t, body_reach(agents[ai]), reach, own_h, needs_sight,
			best, best_dist, best_hp, best_factor, sight_checks);
	}
	if (best == 0xFFFFFFFFu) {
		// Bosses first: with the closest rule a boss's near edge often wins anyway.
		for (uint i = 0u; i < boss_count(); i++) {
			uint ai = boss_at(i);
			consider(ai, t, body_reach(agents[ai]), reach, own_h, needs_sight,
				best, best_dist, best_hp, best_factor, sight_checks);
		}
		for (int by = lo.y; by <= hi.y; by++) {
			for (int bx = lo.x; bx <= hi.x; bx++) {
				uint b = uint(by) * p.bins + uint(bx);
				uint n = min(bin_counts[b], p.bin_cap);
				for (uint i = 0u; i < n; i++) {
					consider(bin_items[b * p.bin_cap + i], t, 0.0, reach, own_h, needs_sight,
						best, best_dist, best_hp, best_factor, sight_checks);
				}
			}
		}
	}
	// The horde: its closest front competes with the agent found by distance (strongest rule:
	// only when no agent is in reach). A Drill holding the horde stays on it.
	bool on_horde = false;
	vec2 horde_at = vec2(0.0);
	uint horde_layer = HL_GROUND;
	if ((p.flags & TF_HORDE) != 0u && (t.mode == 0u || best == 0xFFFFFFFFu || t.target == HORDE_TARGET)) {
		float horde_dist = best == 0xFFFFFFFFu || t.target == HORDE_TARGET ? 1e30 : best_dist;
		float horde_factor;
		on_horde = find_horde(t, reach, own_h, needs_sight, horde_dist, sight_checks, horde_at, horde_layer, horde_factor);
		if (on_horde) {
			best_factor = horde_factor;
		}
	}
	if (best == 0xFFFFFFFFu && !on_horde) {
		// Nothing in range: dig marked rock if there is a face in reach, else rescan shortly.
		if ((p.flags & TF_DIG) != 0u && dig_shot(t, idx, own_h, damage_scale, cooldown)) {
			t.timer = cooldown * (0.9 + 0.2 * rand01(h));
			t.ammo -= 1.0;
		} else {
			t.target = 0u; // A Drill with nothing to hold starts its next ramp over.
			t.ramp = 0.0;
			set_beam(t, vec2(0.0));
			t.timer = IDLE_RETRY * (0.75 + 0.5 * rand01(h));
		}
		t.range = turrets[idx].range;
		store(idx, t);
		return;
	}
	vec2 target = on_horde ? horde_at : agents[best].pos;
	float lift = on_horde ? (horde_layer == HL_AIR ? FLYER_HEIGHT : TARGET_HEIGHT) : target_lift(agents[best]);
	t.timer = cooldown * (0.9 + 0.2 * rand01(h));
	t.ammo -= 1.0;
	spend_element(t);

	if (t.kind == T_GUN) {
		float amount = T_DAMAGE[T_GUN] * damage_scale * best_factor;
		if ((p.flags & TF_BULLETS) != 0u) {
			// The bullet earns its XP when it lands (bullets.glsl, through xp_gain).
			vec2 d = on_horde ? fire_bullet_at(idx, t.pos, horde_at, amount, t.range * best_factor, h)
				: fire_bullet(idx, t.pos, best, amount, t.range * best_factor, h);
			plot(ivec2(t.pos + d * 3.0), vec3(1.0, 0.95, 0.6)); // Muzzle flash.
		} else {
			t.xp += on_horde ? horde_hit(ivec2(horde_at), horde_layer, amount, DT_BLUDGEON, false) : hit(best, amount, DT_BLUDGEON, best_hp);
			draw_line(t.pos, target, vec3(1.0, 0.95, 0.6));
		}
	} else if (t.kind == T_RAIL) {
		// Drill: a pulse of its beam. Held on the same target the beam ramps up (DRILL_RAMP_MAX
		// after DRILL_RAMP_TIME); a new target starts over. The beam runs level past the target
		// to full range, through every enemy on the line, boring into rock (rail_beam).
		uint held_id = on_horde ? HORDE_TARGET : best + 1u;
		t.ramp = t.target == held_id ? t.ramp + cooldown : 0.0;
		t.target = held_id;
		float held = clamp(t.ramp / DRILL_RAMP_TIME, 0.0, 1.0);
		float pulse = T_DAMAGE[T_RAIL] * damage_scale * best_factor * (1.0 + (DRILL_RAMP_MAX - 1.0) * held);
		float eye = own_h + EYE_HEIGHT;
		float aim = height_at(ivec2(target)) + lift;
		float beam = t.range * best_factor;
		if (p.use_sight != 0u) {
			beam = rail_beam(t.pos, eye, target, aim, beam, pulse, false);
		}
		vec2 end = t.pos + normalize(target - t.pos + vec2(1e-5)) * beam;
		for (int by = lo.y; by <= hi.y; by++) {
			for (int bx = lo.x; bx <= hi.x; bx++) {
				uint b = uint(by) * p.bins + uint(bx);
				uint n = min(bin_counts[b], p.bin_cap);
				for (uint i = 0u; i < n; i++) {
					uint ai = bin_items[b * p.bin_cap + i];
					Agent a = agents[ai];
					if (a.hp > 0.0 && segment_distance(a.pos, t.pos, end) < 1.0 + body_reach(a)) {
						t.xp += hit(ai, pulse, DT_PIERCE, a.hp);
					}
				}
			}
		}
		for (uint i = 0u; i < boss_count(); i++) {
			uint ai = boss_at(i);
			Agent a = agents[ai];
			if (a.hp > 0.0 && segment_distance(a.pos, t.pos, end) < 1.0 + body_reach(a)) {
				t.xp += hit(ai, pulse, DT_PIERCE, a.hp);
			}
		}
		if ((p.flags & TF_HORDE) != 0u) {
			t.xp += horde_beam(t, t.pos, end, pulse);
		}
		set_beam(t, end - t.pos);
		draw_beam(t);
	} else if (t.kind == T_FLAME) {
		// Sprayer: a cone of water toward the target. Every ground enemy in it takes a little
		// damage, and the ground under some of them, plus a few spots in the cone, gets wet.
		// With Fire charges it is a flamethrower: enemies burn (element_hit) and the ground
		// under them and in the cone catches fire; no wetting, no push.
		bool flames = shot_element == EL_FIRE;
		vec2 aim = normalize(target - t.pos + vec2(1e-5));
		float cone = t.range * best_factor;
		float damage = T_DAMAGE[T_FLAME] * damage_scale;
		uint n_hit = 0u;
		for (int by = lo.y; by <= hi.y; by++) {
			for (int bx = lo.x; bx <= hi.x; bx++) {
				uint b = uint(by) * p.bins + uint(bx);
				uint n = min(bin_counts[b], p.bin_cap);
				for (uint i = 0u; i < n; i++) {
					uint ai = bin_items[b * p.bin_cap + i];
					Agent a = agents[ai];
					vec2 d = a.pos - t.pos;
					float dist = length(d);
					if (dist > cone || !targetable(a, t) || dot(d, aim) < FLAME_CONE_COS * dist - 1.0) {
						continue;
					}
					t.xp += hit(ai, damage, DT_AREA, a.hp);
					if (flames) {
						ignite(a.pos, t.pos, hash3(idx, p.frame, ai));
					} else {
						wet(a.pos, t.pos, hash3(idx, p.frame, ai), SPRAY_WET);
						give_status(ai, ST_WET, SPRAY_WET_SECONDS);
						push_agent(ai, d / max(dist, 1e-3) * SPRAY_PUSH * 2.0 / (1.0 + float(body_size(variants[a.variant]))));
					}
					n_hit++;
				}
			}
		}
		for (uint i = 0u; i < boss_count(); i++) {
			uint ai = boss_at(i);
			Agent a = agents[ai];
			vec2 d = a.pos - t.pos;
			float dist = max(length(d) - body_reach(a), 0.0);
			if (dist <= cone && targetable(a, t) && dot(normalize(d + vec2(1e-5)), aim) >= FLAME_CONE_COS - 0.1) {
				t.xp += hit(ai, damage, DT_AREA, a.hp);
				if (!flames) {
					give_status(ai, ST_WET, SPRAY_WET_SECONDS); // Wet, but too big to push.
				}
			}
		}
		// The horde: every seen stack in the cone, row by row out from the nozzle (every enemy
		// in a stack is sprayed); the ground under a few of them gets wet or catches fire.
		if ((p.flags & TF_HORDE) != 0u) {
			vec2 across = vec2(-aim.y, aim.x);
			float half_tan = sqrt(1.0 - FLAME_CONE_COS * FLAME_CONE_COS) / FLAME_CONE_COS;
			for (int r = 1; r <= int(cone); r++) {
				int half_w = int(float(r) * half_tan);
				for (int s = -half_w; s <= half_w; s++) {
					vec2 at = t.pos + aim * float(r) + across * float(s);
					ivec2 q = ivec2(at);
					if (count_of(horde_cell_at(q, HL_GROUND)) == 0u || !horde_can_hit(t, q, HL_GROUND)) {
						continue;
					}
					t.xp += horde_hit(q, HL_GROUND, damage, DT_AREA, true);
					n_hit++;
					if (!flames) {
						horde_wet(q, HL_GROUND, SPRAY_WET_SECONDS);
						horde_push(q, HL_GROUND, vec2(q) + 0.5 - t.pos, false, SPRAY_PUSH_TICKS);
					}
					uint hq = hash3(idx, p.frame, uint(r * 64 + s + 32) + 9001u);
					if (rand01(hq) < HORDE_SPRAY_GROUND) {
						if (flames) {
							ignite(at, t.pos, hash(hq));
						} else {
							wet(at, t.pos, hash(hq), 1.0);
						}
					}
				}
			}
		}
		for (int k = 0; k < SPRAY_SPOTS; k++) {
			uint hk = hash3(idx, p.frame, uint(k) + 313u);
			float along = rand01(hk) * cone;
			float side = (rand01(hash(hk)) - 0.5) * 2.0 * along * 0.34;
			vec2 spot = t.pos + aim * along + vec2(-aim.y, aim.x) * side;
			if (flames) {
				ignite(spot, t.pos, hash(hk + 7u));
			} else {
				wet(spot, t.pos, hash(hk + 7u), 1.0);
			}
		}
		// Draw the spray: droplets filling the cone, pale near the nozzle.
		for (int k = 0; k < 14; k++) {
			uint hk = hash3(idx, p.frame, uint(k) + 77u);
			float along = 2.5 + rand01(hk) * (cone - 2.5);
			float side = (rand01(hash(hk)) - 0.5) * 2.0 * along * 0.34;
			vec2 q = t.pos + aim * along + vec2(-aim.y, aim.x) * side;
			plot(ivec2(q), flames ? mix(vec3(1.0, 0.9, 0.5), vec3(0.9, 0.2, 0.05), along / cone)
				: mix(vec3(0.85, 0.95, 1.0), vec3(0.25, 0.5, 0.95), along / cone));
		}
	} else {
		// Mortar: a small blast; the material sim spreads it, damages agents and breaks terrain.
		// The damage upgrade widens it (base radius ~2.2 px).
		ivec2 g0 = ivec2(target);
		float blast_r = 2.24 * damage_scale;
		uint entry = atomicAdd(blast_head, 1u) % BLAST_SLOTS;
		blasts[entry] = Blast(vec2(g0) + 0.5, blast_r, idx + 1u, p.frame, 0u, 0u, 0u);
		int br = int(ceil(blast_r));
		for (int y = -br; y <= br; y++) {
			for (int x = -br; x <= br; x++) {
				ivec2 g = g0 + ivec2(x, y);
				if (float(x * x + y * y) > blast_r * blast_r || g.x < 0 || g.y < 0 || g.x >= p.world_size.x || g.y >= p.world_size.y) {
					continue;
				}
				uint cell = imageLoad(world, g).r;
				if (mat_of(cell) != M_CORE && mat_of(cell) != M_BEDROCK) { // Bedrock never breaks.
					imageStore(world, g, uvec4(with_blast_kind(make_cell(M_BLAST, 5u, shade_of(cell)),
							shot_element != 0u ? shot_element : BLAST_SPARING)));
				}
			}
		}
		// The horde: a shockwave throws the stacks round the crater outward (on every pixel, so
		// stacks pushed onto it keep going until they reach its edge).
		if ((p.flags & TF_HORDE) != 0u) {
			int sr = int(ceil(blast_r * SHOCK_SCALE));
			for (int y = -sr; y <= sr; y++) {
				for (int x = -sr; x <= sr; x++) {
					if (x * x + y * y <= sr * sr && (x != 0 || y != 0)) {
						horde_push(g0 + ivec2(x, y), HL_GROUND, vec2(x, y), true, SHOCK_TICKS);
					}
				}
			}
		}
		// A firebomb (Fire charges): the open ground round the crater catches fire.
		if (shot_element == EL_FIRE) {
			int fr = br + 2;
			for (int y = -fr; y <= fr; y++) {
				for (int x = -fr; x <= fr; x++) {
					float d2 = float(x * x + y * y);
					if (d2 <= blast_r * blast_r || d2 > float(fr * fr)) {
						continue;
					}
					ivec2 g = g0 + ivec2(x, y);
					if (any(lessThan(g, ivec2(0))) || any(greaterThanEqual(g, p.world_size))
							|| rand01(hash3(idx, p.frame, uint((y + 8) * 17 + x + 8) + 5151u)) > 0.6) {
						continue;
					}
					uint cell = imageLoad(world, g).r;
					uint m = mat_of(cell);
					if (m == M_EMPTY || m == M_SMOKE || m == M_GRASS || m == M_BRUSH) { // Piles never burn away.
						imageStore(world, g, uvec4(make_cell(M_FIRE, FLAME_FIRE_LIFE, shade_of(cell))));
					}
				}
			}
		}
	}
	t.range = turrets[idx].range;
	store(idx, t);
}
