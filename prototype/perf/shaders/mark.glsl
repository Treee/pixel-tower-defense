#[compute]
#version 450
// Marks stone and ore in a rectangle for mining (cutting extractors only mine marked cells),
// or clears the marks in it. The mark is a bit in the cell (MARK_BIT), so it goes away by
// itself once the cell is mined or broken.
#include "common.glslinc"

layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0, r32ui) uniform restrict uimage2D world;

layout(push_constant, std430) uniform Params {
	ivec2 size;
	ivec2 origin; // The rectangle's top left cell.
	ivec2 extent; // Its size in cells.
	uint on; // 1 = mark, 0 = clear.
	uint pad0;
} p;

void main() {
	ivec2 offs = ivec2(gl_GlobalInvocationID.xy);
	ivec2 g = p.origin + offs;
	if (any(greaterThanEqual(offs, p.extent)) || any(lessThan(g, ivec2(0))) || any(greaterThanEqual(g, p.size))) {
		return;
	}
	uint c = imageLoad(world, g).r;
	uint m = mat_of(c);
	uint marked = (p.on != 0u && (m == M_STONE || m == M_ORE)) ? (c | MARK_BIT) : (c & ~MARK_BIT);
	if (marked != c) {
		imageStore(world, g, uvec4(marked));
	}
}
