#[compute]
#version 450
// Builds the coarse cost map for the flow field: one cell per cell_px x cell_px world pixels.
// cost < 0 = goal (core), INF = blocked (solids or a cliff), otherwise >= 1 (hazards,
// water and slopes cost more).
#include "common.glslinc"

layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0, r32ui) uniform restrict readonly uimage2D world;
layout(set = 0, binding = 1, r32f) uniform restrict writeonly image2D cost_out;
layout(set = 0, binding = 2, rg32f) uniform restrict readonly image2D height;
// Building footprints (slot + 1 per pixel, see occupancy.glsl).
layout(set = 0, binding = 3, r32ui) uniform restrict readonly uimage2D occupancy;
// The sappers' cost map: the same ground costs, but standing buildings (and the core) are the
// goal, so their distance field leads to the nearest building.
layout(set = 0, binding = 4, r32f) uniform restrict writeonly image2D sap_cost_out;
// The flyers' cost map: open everywhere but rock (user, 2026-12-17: no sky underground). A cell
// is blocked when mostly stone or ore, or by any bedrock pixel (so a thin lining can't leak).
layout(set = 0, binding = 5, r32f) uniform restrict writeonly image2D fly_cost_out;
// The pixel horde's diggers' cost map (phase E; user, 2026-12-21: diggers break up turtling, so
// they prefer digging through rock and defenses to walking round): rock and buildings cost only
// DIG_EXTRA more than open ground, so their field leads roughly straight at the core. Bedrock and
// cliffs still block.
layout(set = 0, binding = 6, r32f) uniform restrict writeonly image2D dig_cost_out;
const float DIG_EXTRA = 0.5;

// Extra cost of a cell fully covered by buildings: enemies take a detour around a base when
// there is one and chew through it when there isn't (buildings never block outright).
const float BUILDING_COST = 24.0;

layout(push_constant, std430) uniform Params {
	ivec2 flow_size;
	ivec2 world_size;
	uint cell_px;
	uint buildings_block; // 0 = buildings don't affect paths (perf scene).
	uint pad1;
	uint pad2;
} p;

void main() {
	ivec2 g = ivec2(gl_GlobalInvocationID.xy);
	if (g.x >= p.flow_size.x || g.y >= p.flow_size.y) {
		return;
	}
	int n = int(p.cell_px);
	float solid = 0.0;
	float rock = 0.0;
	float slow = 0.0;
	float hazard = 0.0;
	bool goal = false;
	bool bedrock = false;
	float built = 0.0;
	float steepest = 0.0;
	float slope_sum = 0.0;
	for (int y = 0; y < n; y++) {
		for (int x = 0; x < n; x++) {
			ivec2 q = g * n + ivec2(x, y);
			float h = imageLoad(height, q).r;
			float sx = abs(imageLoad(height, min(q + ivec2(1, 0), p.world_size - 1)).r - h);
			float sy = abs(imageLoad(height, min(q + ivec2(0, 1), p.world_size - 1)).r - h);
			steepest = max(steepest, max(sx, sy));
			slope_sum += max(sx, sy);
			uint m = mat_of(imageLoad(world, q).r);
			goal = goal || m == M_CORE;
			bedrock = bedrock || m == M_BEDROCK;
			solid += is_solid(m) ? 1.0 : 0.0;
			rock += is_opaque(m) ? 1.0 : 0.0;
			if (p.buildings_block != 0u) {
				built += imageLoad(occupancy, q).r != 0u ? 1.0 : 0.0;
			}
			slow += 2.0 * (1.0 - min(ground_speed(m), 1.0)); // Liquids and mud 1, snow 0.4.
			// Lava costs about what mud does (a full cell 4): paths go round pools but cross a band
			// when they must. Costlier, the horde's per-pixel field gets ridges where the cheapest
			// crossing cuts a corner, and stacks stall at the edge (phase 3 ring test).
			hazard += (m == M_FIRE || m == M_BLAST) ? 4.0 : (m == M_LAVA ? 1.0 : (m == M_POISON ? 1.5 : 0.0));
		}
	}
	float count = float(n * n);
	float cost;
	float sap_cost;
	if (goal) {
		cost = -1.0;
		sap_cost = -1.0;
	} else if (solid * 2.0 >= count || steepest > CLIFF_STEP || bedrock) {
		// Any bedrock blocks the cell: enemies can't chew free of it, so the field must never
		// route them through a thin bedrock line that only half covers a cell.
		cost = INF_DIST;
		sap_cost = built > 0.0 ? -1.0 : INF_DIST; // A building on a ledge is still a target.
	} else {
		// A cell partly filled with rock is passable but costly, so paths keep to the clean
		// middle of tunnels instead of grazing their walls (where agents snag on rock pixels).
		cost = 1.0 + 3.0 * slow / count + 3.0 * hazard / count + 2.0 * slope_sum / count + 12.0 * solid / count
				+ BUILDING_COST * built / count;
		sap_cost = built > 0.0 ? -1.0 : cost;
	}
	imageStore(cost_out, g, vec4(cost));
	imageStore(sap_cost_out, g, vec4(sap_cost));
	imageStore(fly_cost_out, g, vec4(goal ? -1.0 : ((bedrock || rock * 2.0 >= count) ? INF_DIST : 1.0)));
	float dig_cost = goal ? -1.0 : ((bedrock || steepest > CLIFF_STEP) ? INF_DIST
		: 1.0 + 3.0 * hazard / count + DIG_EXTRA * (solid + built) / count);
	imageStore(dig_cost_out, g, vec4(dig_cost));
}
