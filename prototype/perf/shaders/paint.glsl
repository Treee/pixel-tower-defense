#[compute]
#version 450
// Paints filled circles of one radius and material into the world (player brush, the ground under
// new buildings), one per workgroup layer (z); circles may overlap. Never overwrites the
// core, and bedrock only when the material carries PAINT_FORCE (the map builder).
#include "common.glslinc"

layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0, r32ui) uniform restrict uimage2D world;
// Centers of all of this tick's strokes (GpuWorld.MAX_PAINTS).
layout(set = 0, binding = 1, std430) restrict readonly buffer Paints {
	ivec2 centers[];
};

layout(push_constant, std430) uniform Params {
	ivec2 size;
	uint first; // This batch's first center.
	int radius;
	uint material;
	uint frame;
	uint pad0;
	uint pad1;
} p;

void main() {
	ivec2 offs = ivec2(gl_GlobalInvocationID.xy) - ivec2(p.radius);
	ivec2 g = centers[p.first + gl_WorkGroupID.z] + offs;
	if (g.x < 0 || g.y < 0 || g.x >= p.size.x || g.y >= p.size.y || dot(offs, offs) > p.radius * p.radius) {
		return;
	}
	uint c = imageLoad(world, g).r;
	bool force = (p.material & PAINT_FORCE) != 0u;
	uint material = p.material & ~PAINT_FORCE;
	if (mat_of(c) == M_CORE || (mat_of(c) == M_BEDROCK && !force)) {
		return;
	}
	uint h = hash3(uint(g.x), uint(g.y), p.frame);
	// Gases and fire are painted sparsely so they read as clouds and flames.
	uint m = material & 0xFFu;
	if ((is_gas(m) || m == M_FIRE) && rand01(h) < 0.5) {
		return;
	}
	uint life = m == M_FIRE ? 40u + (h >> 8) % 30u : (m == M_SMOKE ? 50u : 0u);
	imageStore(world, g, uvec4(make_cell(material, life, shade_of(c))));
}
