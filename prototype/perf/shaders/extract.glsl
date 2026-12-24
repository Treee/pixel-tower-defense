#[compute]
#version 450
// Transmitters pick up what lies on the ground (user, 2026-12-18: turrets break the rock, the
// network gathers it; 2026-12-21: extractors are gone): one workgroup per building slot, each
// transmitter siphoning the debris piles in a circle of the link range at a steady rate (units
// per second, not pixels): rubble into the rubble store (the ammo field), ore bits into the ore
// store. A pile is drained a few units at a time and shrinks until it's gone. Essence shards are
// siphoned the same way but need no store: the units go straight to stats[STAT_ESSENCE].
// A full store stops that work; the CPU empties stores by shipping packets to the core
// (negative ammo_add / ore_add).
#include "common.glslinc"
#include "turret_common.glslinc"

layout(local_size_x = 64) in;
layout(set = 0, binding = 0, r32ui) uniform restrict uimage2D world;
// Chill and EMP frames per building (a transmitter hit by an EMP stops for a while).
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
	float rate; // Debris units per tick each transmitter takes (fractions are rolled).
	uint frame;
	float store_scale; // Upgrade: multiplies every store's size (the magazine field).
	float pickup_reach; // The radius they gather in (the link range).
	uint pad0;
} p;

// Two counters per kind: *_taken reserves this tick's budget (room) before a cell is claimed,
// *_got counts what was really removed from the world. Transmitters with overlapping circles run
// at the same time in other workgroups, so a cell is only ours once the compare-and-swap that
// changes it succeeds: a drop is never counted by two transmitters. A claim that loses the race
// just leaves its reserved budget unused this tick.
shared uint rubble_taken; // Loose rubble.
shared uint bits_taken; // Loose ore bits.
shared uint essence_taken; // Essence shard units.
shared uint rubble_got;
shared uint bits_got;
shared uint essence_got;

// Swaps cell g from what we read (seen) to want; false if another transmitter changed it first.
bool claim(ivec2 g, uint seen, uint want) {
	return imageAtomicCompSwap(world, g, seen, want) == seen;
}

void main() {
	// Slots come in rows of groups (GpuWorld._slot_groups): one dispatch axis holds at most 65535.
	uint idx = gl_WorkGroupID.y * gl_NumWorkGroups.x + gl_WorkGroupID.x;
	if (idx >= p.turret_count) {
		return;
	}
	Turret t = turrets[idx];
	if (t.kind != T_TRANSMITTER || is_wrecked(t) || building_status[idx * 2u + STATUS_DARK] > p.frame) {
		return; // The whole group returns together, so the barriers below are safe.
	}
	float store = t.magazine * p.store_scale;
	// This tick's siphon: rate units, the fraction rolled per transmitter so the average holds.
	uint siphon = uint(floor(p.rate + rand01(hash3(idx, p.frame, 2711u))));
	uint gather_room = min(uint(max(store - t.ammo, 0.0)), siphon);
	uint bits_room = min(uint(max(store - t.ore, 0.0)), siphon);
	uint essence_room = siphon; // Essence needs no store.
	if (siphon == 0u) {
		return;
	}
	if (gl_LocalInvocationIndex == 0u) {
		rubble_taken = 0u;
		bits_taken = 0u;
		essence_taken = 0u;
		rubble_got = 0u;
		bits_got = 0u;
		essence_got = 0u;
	}
	barrier();
	// Every cell within the circle of the pickup reach.
	int r = int(ceil(p.pickup_reach));
	int side = 2 * r + 1;
	for (int i = int(gl_LocalInvocationIndex); i < side * side; i += 64) {
		ivec2 g = ivec2(t.pos) + ivec2(i % side - r, i / side - r);
		ivec2 off = g - ivec2(t.pos);
		if (any(lessThan(g, ivec2(0))) || any(greaterThanEqual(g, p.size)) || dot(off, off) > r * r) {
			continue;
		}
		uint c = imageLoad(world, g).r;
		uint m = mat_of(c);
		if (!is_debris(m)) {
			continue;
		}
		// A pile: siphon what this tick's budget (and the store) allows, leave the rest lying there.
		uint room = m == M_RUBBLE ? gather_room : (m == M_ESSENCE ? essence_room : bits_room);
		if (room == 0u) {
			continue;
		}
		uint pile = pile_of(c);
		uint before = m == M_RUBBLE ? atomicAdd(rubble_taken, pile)
			: (m == M_ESSENCE ? atomicAdd(essence_taken, pile) : atomicAdd(bits_taken, pile));
		if (before < room) {
			uint got = min(pile, room - before);
			uint left = got < pile ? make_cell(m, pile - got, shade_of(c)) | (c & MARK_BIT) : make_cell(M_EMPTY, 0u, shade_of(c));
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
	barrier();
	if (gl_LocalInvocationIndex == 0u) {
		// The *_got sums never pass the room: every claim was reserved within it first.
		turrets[idx].ammo = min(t.ammo + float(rubble_got), store);
		turrets[idx].ore = min(t.ore + float(bits_got), store);
		if (essence_got > 0u) {
			atomicAdd(stats[STAT_ESSENCE], essence_got);
		}
	}
}
