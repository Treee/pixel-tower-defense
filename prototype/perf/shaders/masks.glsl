#[compute]
#version 450
// World masks for the CPU's game logic (2026-12-16): one byte per world pixel, four packed into
// each uint of the masks buffer, read back about once a second (GpuWorld.masks_read, CPU side
// WorldMasks). Each bit answers one question for the pixel, already spread over a building's
// body, so the CPU checks a spot with one byte instead of many pixels:
//   bit 0 MASK_BODY_ON_ROCK: a building centered here would stand on rock (stone, ore, walls,
//         bedrock, the core, tree trunks), lava or off the map.
//   bit 1 MASK_SOLID: the pixel itself is solid (rock, walls, the core): noise is damped here
//         (NoiseMap.update_openness).
//   bit 2 MASK_BODY_ON_VENT: a building centered here would cover part of a vent (nothing is
//         built on vents; user, 2026-12-28).
//   bit 3 MASK_VENT: the pixel itself is an open vent (no walls on it).
// Later bits go here (keep WorldMasks in step).
#include "common.glslinc"
#include "deco.glslinc"

#define MASK_BODY_ON_ROCK 1u
#define MASK_SOLID 2u
#define MASK_BODY_ON_VENT 4u
#define MASK_VENT 8u
// Half a building's body (BuildingLayout.BODY 5).
#define BODY_HALF 2

layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0, r32ui) uniform restrict readonly uimage2D world;
layout(set = 0, binding = 1, std430) restrict writeonly buffer Masks {
	uint masks[];
};
layout(set = 0, binding = 2, r8ui) uniform restrict readonly uimage2D deco;

layout(push_constant, std430) uniform Params {
	ivec2 world_size;
	int pad0;
	int pad1;
} p;

uint mask_at(ivec2 g) {
	if (is_solid(mat_of(imageLoad(world, g).r))) {
		return MASK_BODY_ON_ROCK | MASK_SOLID;
	}
	uint found = is_vent_deco(deco_kind(imageLoad(deco, g).r)) ? MASK_VENT | MASK_BODY_ON_VENT : 0u;
	for (int dy = -BODY_HALF; dy <= BODY_HALF; dy++) {
		for (int dx = -BODY_HALF; dx <= BODY_HALF; dx++) {
			ivec2 q = g + ivec2(dx, dy);
			if (q.x < 0 || q.y < 0 || q.x >= p.world_size.x || q.y >= p.world_size.y) {
				return MASK_BODY_ON_ROCK;
			}
			uint m = mat_of(imageLoad(world, q).r);
			if (is_solid(m) || m == M_LAVA) {
				return found | MASK_BODY_ON_ROCK; // No building stands on rock, trunks or lava.
			}
			if (is_vent_deco(deco_kind(imageLoad(deco, q).r))) {
				found |= MASK_BODY_ON_VENT;
			}
		}
	}
	return found;
}

void main() {
	ivec2 cell = ivec2(gl_GlobalInvocationID.xy);
	int words_per_row = p.world_size.x / 4;
	if (cell.x >= words_per_row || cell.y >= p.world_size.y) {
		return;
	}
	uint packed = 0u;
	for (int k = 0; k < 4; k++) {
		packed |= mask_at(ivec2(cell.x * 4 + k, cell.y)) << (8 * k);
	}
	masks[cell.y * words_per_row + cell.x] = packed;
}
