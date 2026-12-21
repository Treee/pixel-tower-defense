#[compute]
#version 450
// Collects debris inside the core collect radius: each pile there disappears with a small chance
// per tick and counts as its units of rubble (or ore, or essence) for the player.
#include "common.glslinc"

// Essence shards count this many times their units on the drops map, so the bot's transmitters
// go for a den boss's essence before rubble piles.
#define ESSENCE_DROP_WEIGHT 20u

layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0, r32ui) uniform restrict uimage2D world;
layout(set = 0, binding = 8, std430) restrict buffer Stats {
	uint stats[];
};

layout(push_constant, std430) uniform Params {
	ivec2 size;
	float radius;
	float rate;
	uint frame;
	uint pad0;
	uint pad1;
	uint pad2;
} p;

void main() {
	ivec2 g = ivec2(gl_GlobalInvocationID.xy);
	if (g.x >= p.size.x || g.y >= p.size.y) {
		return;
	}
	uint c = imageLoad(world, g).r;
	bool counting = p.frame % DROPS_EVERY == 0u;
	if (counting && g == ivec2(0)) {
		uint side = heat_side(p.size);
		stats[drops_base(p.size) + side * side] = 1u; // This tick's drops were counted.
	}
	if (!is_debris(mat_of(c))) {
		return;
	}
	if (distance(vec2(g) + 0.5, vec2(p.size) * 0.5) > p.radius) {
		if (counting) { // Out of the core's reach: on the drops map for the transmitters.
			uvec2 cell = uvec2(g) / HEAT_CELL;
			uint weight = mat_of(c) == M_ESSENCE ? ESSENCE_DROP_WEIGHT : 1u;
			atomicAdd(stats[drops_base(p.size) + cell.y * heat_side(p.size) + cell.x], pile_of(c) * weight);
		}
		return;
	}
	if (rand01(hash3(uint(g.x), uint(g.y), p.frame + 31337u)) < p.rate) {
		imageStore(world, g, uvec4(make_cell(M_EMPTY, 0u, shade_of(c))));
		uint m = mat_of(c);
		atomicAdd(stats[m == M_RUBBLE ? 2u : (m == M_ESSENCE ? STAT_ESSENCE : 5u)], pile_of(c)); // 5: ore bits.
	}
}
