#[compute]
#version 450
// Fog of war: marks what the core and the turrets can see, into a visibility image that is
// being built (GpuWorld swaps it in once every viewer has had its turn).
// One invocation per (viewer, ray). Each ray walks outward from the viewer's eye, keeping the
// steepest ground slope seen so far (the horizon): a pixel is visible when the line to it
// clears that horizon, so one walk gives correct line of sight for every pixel on the ray.
// Viewers take turns: this tick only handles viewers whose index % rounds == phase.
#include "common.glslinc"
#include "turret_common.glslinc"

layout(local_size_x = 64) in;
layout(set = 0, binding = 0, rg32f) uniform restrict readonly image2D height;
layout(set = 0, binding = 1, std430) restrict readonly buffer Turrets {
	Turret turrets[];
};
// Bit 0: the ground is visible. Bit 1: the air above it is (flyers can be seen there).
layout(set = 0, binding = 2, r32ui) uniform restrict uimage2D vis_build;
layout(set = 0, binding = 3, r32ui) uniform restrict readonly uimage2D world;

layout(push_constant, std430) uniform Params {
	ivec2 world_size;
	uint turret_count; // The core is viewer number turret_count.
	uint rounds;
	uint phase;
	uint rays; // Rays per viewer at most (enough for the largest sight radius).
	vec2 core_pos;
	float core_sight;
	float core_eye; // The core looks out from higher up than a turret.
	float sight_scale; // Sight range upgrade: multiplies every viewer's sight.
	float eye_bonus; // Mast height upgrade: levels added to every viewer's eye.
} p;

float height_at(ivec2 q) {
	return imageLoad(height, clamp(q, ivec2(0), p.world_size - 1)).r;
}
bool blocks_sight(ivec2 q) {
	return is_opaque(mat_of(imageLoad(world, clamp(q, ivec2(0), p.world_size - 1)).r));
}
#include "sight.glslinc"

void main() {
	uint viewer = gl_GlobalInvocationID.y * p.rounds + p.phase;
	uint ray = gl_GlobalInvocationID.x;
	if (viewer > p.turret_count) {
		return;
	}
	vec2 pos;
	float sight;
	float eye_lift = EYE_HEIGHT + p.eye_bonus;
	if (viewer == p.turret_count) {
		pos = p.core_pos;
		sight = p.core_sight;
		eye_lift = p.core_eye + p.eye_bonus;
	} else {
		Turret t = turrets[viewer];
		if (t.kind == T_NONE) {
			return;
		}
		pos = t.pos;
		sight = t.sight;
	}
	sight *= p.sight_scale;
	float reach = sight * MAX_HIGH_GROUND;
	// Enough rays that neighbors are under a pixel apart at the far end.
	uint needed = min(uint(ceil(6.2832 * reach)), p.rays);
	if (ray >= needed) {
		return;
	}
	float angle = 6.2832 * (float(ray) + 0.5) / float(needed);
	vec2 dir = vec2(cos(angle), sin(angle));
	float own_h = height_at(ivec2(pos));
	float eye = own_h + eye_lift;
	float horizon = -1e30;
	ivec2 last = ivec2(-1);
	int steps = int(ceil(reach));
	for (int i = 1; i <= steps; i++) {
		float s = float(i);
		ivec2 q = ivec2(pos + dir * s);
		if (q.x < 0 || q.y < 0 || q.x >= p.world_size.x || q.y >= p.world_size.y) {
			break;
		}
		float hg = height_at(q);
		if (q != last && s <= sight * high_ground_factor(own_h, hg)) {
			uint bits = 0u;
			if ((hg + TARGET_HEIGHT - eye) / s >= horizon) {
				bits |= 1u;
			}
			if ((hg + FLYER_HEIGHT - eye) / s >= horizon) {
				bits |= 2u;
			}
			// Read first: near a viewer many rays cross the same pixel, and atomics serialize.
			if (bits != 0u && (imageLoad(vis_build, q).r & bits) != bits) {
				imageAtomicOr(vis_build, q, bits);
			}
		}
		last = q;
		horizon = max(horizon, (hg - eye) / s);
		if (blocks_sight(q)) {
			break; // The rock face is seen; nothing behind it.
		}
	}
	// The viewer always sees its own spot.
	if (ray == 0u) {
		imageAtomicOr(vis_build, ivec2(pos), 3u);
	}
}
