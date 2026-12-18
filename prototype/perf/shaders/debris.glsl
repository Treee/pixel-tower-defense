#[compute]
#version 450
// Flying debris: rubble and ore bits from kills and hits are thrown outward as particles (the
// agents pass spawns them). Each one slows down, stops at rock, and lands in the first open
// pixel near where it stopped, or merges into a pile of the same material there (up to PILE_MAX
// units per pixel; whatever finds no room nearby is lost).
// While paused they are only drawn.
#include "common.glslinc"

layout(local_size_x = 64) in;
layout(set = 0, binding = 0, r32ui) uniform restrict uimage2D world;
layout(set = 0, binding = 2, rgba8) uniform restrict writeonly image2D color_out;
layout(set = 0, binding = 14, std430) restrict buffer Debris {
	uint debris_head;
	uint debris_pad[3];
	Particle particles[];
};

layout(push_constant, std430) uniform Params {
	ivec2 world_size;
	uint frame;
	float dt;
	uint frozen; // 1 = the game is paused: only draw.
	uint pad0;
	uint pad1;
	uint pad2;
} p;

const float DRAG = 0.85; // Speed kept per tick.
const ivec2 LAND_ORDER[9] = ivec2[9](ivec2(0, 0), ivec2(0, -1), ivec2(-1, 0), ivec2(1, 0), ivec2(0, 1),
	ivec2(-1, -1), ivec2(1, -1), ivec2(-1, 1), ivec2(1, 1));

bool inside(ivec2 g) {
	return all(greaterThanEqual(g, ivec2(0))) && all(lessThan(g, p.world_size));
}

// Puts the particle's units down around where it stopped: into the first cell that is open or
// holds a pile of the same material with room, spilling what doesn't fit to the next cell. The
// compare-and-swap keeps particles landing on the same cell at once from losing units; a cell
// that keeps changing under us is retried a few times, then skipped.
void land(Particle d) {
	ivec2 g0 = ivec2(d.pos);
	uint left = max(d.amount, 1u);
	for (int i = 0; i < 9 && left > 0u; i++) {
		ivec2 g = g0 + LAND_ORDER[i];
		if (!inside(g)) {
			continue;
		}
		for (int attempt = 0; attempt < 4; attempt++) {
			uint c = imageLoad(world, g).r;
			uint m = mat_of(c);
			uint have = m == M_EMPTY ? 0u : (m == d.mat ? pile_of(c) : PILE_MAX);
			uint put = min(left, PILE_MAX - have);
			if (put == 0u) {
				break;
			}
			uint pile = make_cell(d.mat, have + put, shade_of(c)) | (c & MARK_BIT);
			if (imageAtomicCompSwap(world, g, c, pile) == c) {
				left -= put;
				break;
			}
		}
	}
}

void main() {
	uint i = gl_GlobalInvocationID.x;
	if (i >= DEBRIS_SLOTS) {
		return;
	}
	Particle d = particles[i];
	if (d.life == 0u) {
		return;
	}
	if (p.frozen == 0u) {
		vec2 next = d.pos + d.vel * p.dt;
		ivec2 g = ivec2(next);
		if (!inside(g) || is_solid(mat_of(imageLoad(world, g).r))) {
			d.life = 1u; // Hit rock (or the map edge): drop here.
		} else {
			d.pos = next;
			d.vel *= DRAG;
		}
		d.life -= 1u;
		if (d.life == 0u) {
			land(d);
			particles[i] = d;
			return;
		}
		particles[i] = d;
	}
	vec3 col = d.mat == M_ORE_BITS ? PAL_BITS_HI : (d.mat == M_ESSENCE ? PAL_ESSENCE_HI : PAL_RUBBLE_HI);
	imageStore(color_out, ivec2(d.pos), vec4(col, TAG_UNIT));
}
