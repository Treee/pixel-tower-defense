#[compute]
#version 450
// One relaxation step of the distance-to-core field: every cell takes the cheapest
// neighbor plus its own cost. Recomputing from neighbors (never keeping the old value)
// lets distances grow again when walls appear, so the field tracks terrain changes.
#include "common.glslinc"

layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0, r32f) uniform restrict readonly image2D cost;
layout(set = 0, binding = 1, r32f) uniform restrict readonly image2D dist_in;
layout(set = 0, binding = 2, r32f) uniform restrict writeonly image2D dist_out;

layout(push_constant, std430) uniform Params {
	ivec2 flow_size;
	// Alternate routes (big waves): every cell's cost is warped by smooth noise from this seed,
	// up to 1 + route_warp times, so each route field prefers its own side of open ground and of
	// wide tunnels. 0 warp = the true cheapest field.
	uint route_seed;
	float route_warp;
} p;

// Feature size of the warp, in flow cells: patches big enough to bend whole routes.
const float ROUTE_NOISE_CELLS = 7.0;

// Whether the cell at [param n] can be walked (in the map and not blocked).
bool open_at(ivec2 n) {
	if (n.x < 0 || n.y < 0 || n.x >= p.flow_size.x || n.y >= p.flow_size.y) {
		return false;
	}
	return imageLoad(cost, n).r < INF_DIST * 0.5;
}

void main() {
	ivec2 g = ivec2(gl_GlobalInvocationID.xy);
	if (g.x >= p.flow_size.x || g.y >= p.flow_size.y) {
		return;
	}
	float c = imageLoad(cost, g).r;
	if (p.route_warp > 0.0 && c > 0.0 && c < INF_DIST * 0.5) {
		vec2 shift = vec2(float(p.route_seed % 997u), float((p.route_seed / 997u) % 991u)) * 13.0;
		c *= 1.0 + p.route_warp * value_noise(vec2(g) + shift, ROUTE_NOISE_CELLS);
	}
	float best = INF_DIST;
	if (c < 0.0) {
		best = 0.0;
	} else if (c < INF_DIST * 0.5) {
		// Which side neighbors are open: a diagonal step needs both cells beside it open, so
		// the field never cuts a corner through a thin wall (agents can't squeeze through).
		bool open_x[2] = bool[2](open_at(g + ivec2(-1, 0)), open_at(g + ivec2(1, 0)));
		bool open_y[2] = bool[2](open_at(g + ivec2(0, -1)), open_at(g + ivec2(0, 1)));
		for (int dy = -1; dy <= 1; dy++) {
			for (int dx = -1; dx <= 1; dx++) {
				ivec2 n = g + ivec2(dx, dy);
				if ((dx == 0 && dy == 0) || n.x < 0 || n.y < 0 || n.x >= p.flow_size.x || n.y >= p.flow_size.y) {
					continue;
				}
				if (dx != 0 && dy != 0 && !(open_x[(dx + 1) / 2] && open_y[(dy + 1) / 2])) {
					continue;
				}
				float step_cost = (dx != 0 && dy != 0) ? c * 1.4142 : c;
				best = min(best, imageLoad(dist_in, n).r + step_cost);
			}
		}
		best = min(best, INF_DIST);
	}
	imageStore(dist_out, g, vec4(best));
}
