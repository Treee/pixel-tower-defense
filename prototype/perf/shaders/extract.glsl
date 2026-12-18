#[compute]
#version 450
// Extractors work the ground in a square around them (reach = half the side, so cuts tile
// cleanly): one workgroup per building slot. Transmitters (user, 2026-12-18: they pick up what
// turrets break) gather like an extractor in Gather mode, in a circle of the link range.
// - Always: siphons loose debris piles in reach at a steady rate (units per second, not
//   pixels): rubble into the rubble store (the ammo field), ore bits into the ore store. A pile
//   is drained a few units at a time and shrinks until it's gone. Essence shards are siphoned
//   the same way but need no store: the units go straight to stats[STAT_ESSENCE].
// - Cutting (mode 1) also mines marked ore pixels into the ore store and grinds marked stone
//   into the rubble store (the player marks them with the Mark tool), both slower than
//   gathering: at most one pixel of each every few ticks.
// - Clearing (mode 2) cuts like mode 1 but takes every stone and ore pixel in its square,
//   marked or not.
//   Ground stone also yields an ore with a small chance. Mined pixels leave open ground.
// A full store stops that work; the CPU empties stores by shipping packets to the core
// (negative ammo_add / ore_add).
#include "common.glslinc"
#include "turret_common.glslinc"

layout(local_size_x = 64) in;
layout(set = 0, binding = 0, r32ui) uniform restrict uimage2D world;
// Chill and EMP frames per building (an extractor hit by an EMP stops for a while).
layout(set = 0, binding = 17, std430) restrict readonly buffer BuildingStatus {
	uint building_status[];
};
layout(set = 0, binding = 7, std430) restrict buffer Turrets {
	Turret turrets[];
};
// Per-tick counters (see agents.glsl): essence picked up goes in stats[STAT_ESSENCE].
layout(set = 0, binding = 8, std430) restrict buffer Stats {
	uint stats[];
};

layout(push_constant, std430) uniform Params {
	ivec2 size;
	uint turret_count;
	float rate; // Siphon: debris units per tick each extractor takes (fractions are rolled).
	uint frame;
	uint grind_every; // Extract: ticks per stone pixel ground into rubble.
	uint ore_every; // Extract: ticks per ore pixel mined.
	float stone_ore_chance; // Extract: chance that a ground stone pixel also yields one ore.
	float reach_scale; // Upgrade: multiplies every extractor's reach (its range field).
	float store_scale; // Upgrade: multiplies every extractor's store size (its magazine field).
	float pickup_reach; // Transmitters: radius they gather in (the link range).
	uint pad0;
} p;

// Extract mode only takes a pixel when this random roll passes, so it picks spots all over
// its reach instead of eating from one corner.
const float EXTRACT_PICK = 0.05;

// Two counters per kind: *_taken reserves this tick's budget (room) before a cell is claimed,
// *_got counts what was really removed from the world. Extractors with overlapping squares run
// at the same time in other workgroups, so a cell is only ours once the compare-and-swap that
// changes it succeeds: a drop is never counted by two extractors. A claim that loses the race
// just leaves its reserved budget unused this tick.
shared uint rubble_taken; // Loose rubble.
shared uint stone_taken; // Stone ground into rubble.
shared uint ore_taken;
shared uint bits_taken; // Loose ore bits.
shared uint essence_taken; // Essence shard units.
shared uint rubble_got;
shared uint stone_got;
shared uint ore_got;
shared uint stone_ore; // Ore found in ground stone this tick.
shared uint bits_got;
shared uint essence_got;

// Swaps cell g from what we read (seen) to want; false if another extractor changed it first.
bool claim(ivec2 g, uint seen, uint want) {
	return imageAtomicCompSwap(world, g, seen, want) == seen;
}

void main() {
	uint idx = gl_WorkGroupID.x;
	if (idx >= p.turret_count) {
		return;
	}
	Turret t = turrets[idx];
	bool picker = t.kind == T_TRANSMITTER;
	if ((t.kind != T_EXTRACTOR && !picker) || is_wrecked(t) || building_status[idx * 2u + STATUS_DARK] > p.frame) {
		return; // The whole group returns together, so the barriers below are safe.
	}
	bool cutting = !picker && t.mode >= 1u;
	bool clearing = t.mode == 2u;
	float store = t.magazine * p.store_scale;
	uint rubble_room = uint(max(store - t.ammo, 0.0));
	uint ore_room = uint(max(store - t.ore, 0.0));
	// This tick's siphon: rate units, the fraction rolled per extractor so the average holds.
	uint siphon = uint(floor(p.rate + rand01(hash3(idx, p.frame, 2711u))));
	uint gather_room = min(rubble_room, siphon);
	uint bits_room = min(ore_room, siphon); // Loose ore bits are siphoned in every mode.
	uint essence_room = siphon; // So are essence shards, store or no store.
	uint grind_room = 0u;
	if (cutting) {
		// Staggered by slot so extractors don't all mine on the same tick.
		grind_room = (p.frame + idx) % p.grind_every == 0u ? min(rubble_room, 1u) : 0u;
		ore_room = (p.frame + idx) % p.ore_every == 0u ? min(ore_room, 1u) : 0u;
	} else {
		ore_room = 0u;
	}
	if (gather_room == 0u && grind_room == 0u && ore_room == 0u && bits_room == 0u && essence_room == 0u) {
		return;
	}
	if (gl_LocalInvocationIndex == 0u) {
		rubble_taken = 0u;
		stone_taken = 0u;
		ore_taken = 0u;
		stone_ore = 0u;
		bits_taken = 0u;
		essence_taken = 0u;
		rubble_got = 0u;
		stone_got = 0u;
		ore_got = 0u;
		bits_got = 0u;
		essence_got = 0u;
	}
	barrier();
	// The reach is a square: every cell within r of the extractor's cell on both axes; a
	// transmitter's is the circle inside its square.
	int r = int(ceil(picker ? p.pickup_reach : t.range * p.reach_scale));
	int side = 2 * r + 1;
	for (int i = int(gl_LocalInvocationIndex); i < side * side; i += 64) {
		ivec2 g = ivec2(t.pos) + ivec2(i % side - r, i / side - r);
		ivec2 off = g - ivec2(t.pos);
		if (any(lessThan(g, ivec2(0))) || any(greaterThanEqual(g, p.size)) || (picker && dot(off, off) > r * r)) {
			continue;
		}
		uint c = imageLoad(world, g).r;
		uint m = mat_of(c);
		float roll = rand01(hash3(uint(g.x), uint(g.y), p.frame + 7177u));
		uint emptied = make_cell(M_EMPTY, 0u, shade_of(c));
		if (is_debris(m)) {
			// A pile: siphon what this tick's budget (and the store) allows, leave the rest lying
			// there.
			uint room = m == M_RUBBLE ? gather_room : (m == M_ESSENCE ? essence_room : bits_room);
			if (room > 0u) {
				uint pile = pile_of(c);
				uint before = m == M_RUBBLE ? atomicAdd(rubble_taken, pile)
					: (m == M_ESSENCE ? atomicAdd(essence_taken, pile) : atomicAdd(bits_taken, pile));
				if (before < room) {
					uint got = min(pile, room - before);
					uint left = got < pile ? make_cell(m, pile - got, shade_of(c)) | (c & MARK_BIT) : emptied;
					if (claim(g, c, left)) {
						if (m == M_RUBBLE) {
							atomicAdd(rubble_got, got);
						} else if (m == M_ESSENCE) {
							atomicAdd(essence_got, got);
						} else {
							atomicAdd(bits_got, got);
						}
					}
				}
			}
		} else if (cutting && (clearing || is_marked(c)) && roll < EXTRACT_PICK) {
			if (m == M_ORE) {
				if (atomicAdd(ore_taken, 1u) < ore_room && claim(g, c, emptied)) {
					atomicAdd(ore_got, 1u);
					atomicAdd(stats[rock_cell(p.size, g)], ROCK_NOISE_ORE); // Mining makes noise.
				}
			} else if (m == M_STONE) {
				if (atomicAdd(stone_taken, 1u) < grind_room && claim(g, c, emptied)) {
					atomicAdd(stone_got, 1u);
					atomicAdd(stats[rock_cell(p.size, g)], ROCK_NOISE_STONE);
					if (rand01(hash3(uint(g.x), uint(g.y), p.frame + 4409u)) < p.stone_ore_chance) {
						atomicAdd(stone_ore, 1u);
					}
				}
			}
		}
	}
	barrier();
	if (gl_LocalInvocationIndex == 0u) {
		// The *_got sums never pass the room: every claim was reserved within it first.
		float rubble = float(rubble_got + stone_got);
		turrets[idx].ammo = min(t.ammo + rubble, store);
		float ore = t.ore + float(ore_got + stone_ore + bits_got);
		turrets[idx].ore = min(ore, store);
		uint essence = essence_got;
		if (essence > 0u) {
			atomicAdd(stats[STAT_ESSENCE], essence);
		}
	}
}
