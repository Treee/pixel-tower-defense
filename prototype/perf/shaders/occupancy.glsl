#[compute]
#version 450
// Stamps every building's footprint (slot + 1) into the occupancy image, so the agents pass
// knows which building blocks a pixel and the flow field can route around bases. Runs only
// when buildings changed; the image is cleared first. One workgroup per building slot.
#include "common.glslinc"
#include "turret_common.glslinc"

layout(local_size_x = 64) in;
layout(set = 0, binding = 7, std430) restrict readonly buffer Turrets {
	Turret turrets[];
};
layout(set = 0, binding = 10, r32ui) uniform restrict writeonly uimage2D occupancy;

layout(push_constant, std430) uniform Params {
	ivec2 world_size;
	uint turret_count;
	uint pad0;
} p;

void main() {
	// Slots come in rows of groups (GpuWorld._slot_groups): one dispatch axis holds at most 65535.
	uint idx = gl_WorkGroupID.y * gl_NumWorkGroups.x + gl_WorkGroupID.x;
	uint i = gl_LocalInvocationID.x;
	const int side = FOOTPRINT_HALF * 2 + 1;
	if (idx >= p.turret_count || i >= uint(side * side)) {
		return;
	}
	Turret t = turrets[idx];
	if (t.kind == T_NONE) {
		return;
	}
	ivec2 q = ivec2(t.pos) + ivec2(int(i) % side, int(i) / side) - ivec2(FOOTPRINT_HALF);
	if (q.x >= 0 && q.y >= 0 && q.x < p.world_size.x && q.y < p.world_size.y) {
		imageStore(occupancy, q, uvec4(idx + 1u));
	}
}
