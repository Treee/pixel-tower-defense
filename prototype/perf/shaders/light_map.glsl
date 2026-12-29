#[compute]
#version 450
// Light map: the light that fire, acid, blasts, railgun beams and pulse rings give off, at a
// quarter of the world's resolution (one cell per CELL x CELL pixels), so the lighting pass can
// add it cheaply. Alpha holds the share of building pixels instead, blurred the same way: the
// lighting pass turns it into the buildings' soft glow at night. Three modes, run in order each frame:
//   0 gather: each cell averages the light of the glowing pixels in its block into map_a;
//   1 blur across: map_a -> map_b;  2 blur down: map_b -> map_a.
// The blurred map_a is what light.glsl reads.
#include "common.glslinc"

layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0, r32ui) uniform restrict readonly uimage2D world;
layout(set = 0, binding = 1, rgba8) uniform restrict readonly image2D color_in;
layout(set = 0, binding = 2, rgba16f) uniform restrict image2D map_a;
layout(set = 0, binding = 3, rgba16f) uniform restrict image2D map_b;

layout(push_constant, std430) uniform Params {
	ivec2 world_size;
	ivec2 map_size;
	uint mode;
	uint pad0;
	uint pad1;
	uint pad2;
} p;

const int CELL = 4;
// Light colors (strength in the color: blasts flare brightest).
const vec3 FIRE_LIGHT = vec3(1.0, 0.5, 0.16);
const vec3 ACID_LIGHT = vec3(0.3, 0.8, 0.18);
const vec3 BLAST_LIGHT = vec3(2.2, 1.8, 1.2);
const vec3 LAVA_LIGHT = vec3(0.9, 0.32, 0.06);
// Blur weights for offsets 0..4 cells (a Gaussian, sums to 1 over -4..4).
const float WEIGHTS[5] = float[5](0.20, 0.175, 0.12, 0.065, 0.0275);

// [param drawn] is the color image's pixel at [param q] (its alpha says what drew it).
vec3 emission(ivec2 q, vec4 drawn) {
	uint c = imageLoad(world, q).r;
	uint m = mat_of(c);
	float life = float(life_of(c));
	if (m == M_FIRE) {
		return FIRE_LIGHT * (0.5 + 0.5 * min(life / 30.0, 1.0));
	}
	if (m == M_ACID) {
		return ACID_LIGHT * min(life / 60.0, 1.0);
	}
	if (m == M_BLAST) {
		uint element = blast_element_of(c);
		return element == 0u ? BLAST_LIGHT : ELEMENT_TINT[element] * 1.9; // As bright, in its color.
	}
	if (m == M_LAVA) {
		return LAVA_LIGHT;
	}
	if (drawn.a < 0.4) {
		return drawn.rgb * 1.5; // Beams and pulse rings.
	}
	return vec3(0.0);
}

void main() {
	ivec2 cell = ivec2(gl_GlobalInvocationID.xy);
	if (cell.x >= p.map_size.x || cell.y >= p.map_size.y) {
		return;
	}
	if (p.mode == 0u) {
		vec4 sum = vec4(0.0);
		ivec2 base = cell * CELL;
		for (int y = 0; y < CELL; y++) {
			for (int x = 0; x < CELL; x++) {
				ivec2 q = base + ivec2(x, y);
				if (q.x < p.world_size.x && q.y < p.world_size.y) {
					vec4 drawn = imageLoad(color_in, q);
					sum.rgb += emission(q, drawn);
					sum.a += (drawn.a > 0.4 && drawn.a < 0.62) ? 1.0 : 0.0; // A building body (TAG_BUILDING).
				}
			}
		}
		imageStore(map_a, cell, sum / float(CELL * CELL));
		return;
	}
	ivec2 step_dir = p.mode == 1u ? ivec2(1, 0) : ivec2(0, 1);
	vec4 sum = vec4(0.0);
	for (int i = -4; i <= 4; i++) {
		ivec2 q = clamp(cell + step_dir * i, ivec2(0), p.map_size - 1);
		vec4 v = p.mode == 1u ? imageLoad(map_a, q) : imageLoad(map_b, q);
		sum += v * WEIGHTS[abs(i)];
	}
	if (p.mode == 1u) {
		imageStore(map_b, cell, sum);
	} else {
		imageStore(map_a, cell, sum);
	}
}
