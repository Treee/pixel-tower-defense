#[compute]
#version 450
// Generates the world (and, on the surface, each pixel's biome): a height map (rolling hills, terraced cliffs, canyons, a flat plateau
// for the core), then materials picked from height, slope and noise. Optionally a cocoon:
// a solid stone disc around the core's hollow, with winding enemy tunnels through it.
// Materials picked from height, slope and noise. Water fills the low
// basins and ore runs in veins through the stone; the settle passes that run afterwards move liquids and gases to rest.
#include "common.glslinc"
#include "cocoon.glslinc"
#include "biome.glslinc"

layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0, r32ui) uniform restrict writeonly uimage2D world;
layout(set = 0, binding = 1, rg32f) uniform restrict writeonly image2D height_out;

// The underground world's plan (CaveLayout.to_bytes): open ground within radius of segment a-b,
// the edge moved up to rough px by noise. Kinds: CAVE_OPEN carves floor, CAVE_ORE fills ore.
#define CAVE_OPEN 0u
#define CAVE_ORE 1u
struct CaveShape {
	vec2 a;
	vec2 b;
	float radius;
	float rough;
	uint kind;
	uint pad;
};
layout(set = 0, binding = 2, std430) restrict readonly buffer CaveShapes {
	CaveShape cave_shapes[];
};

// The surface world's plan (SurfaceLayout): one region seed per grid cell (row-major,
// region_side × region_side), and the clearings for nests and dens.
struct Region {
	vec2 pos;
	uint biome;
	uint pad;
};
layout(set = 0, binding = 3, std430) restrict readonly buffer Regions {
	Region regions[];
};
struct Site {
	vec2 pos;
	float radius;
	uint kind;
};
layout(set = 0, binding = 4, std430) restrict readonly buffer Sites {
	Site sites[];
};
layout(set = 0, binding = 5, std430) restrict readonly buffer Biomes {
	Biome biomes[];
};
// Each pixel's biome id (BIOME_CLASSIC off the surface world).
layout(set = 0, binding = 6, r8ui) uniform restrict writeonly uimage2D biome_out;

layout(push_constant, std430) uniform Params {
	ivec2 size;
	uint seed;
	float noise_scale; // Pixels per material patch.
	float core_radius;
	float clear_radius; // Flat, empty plateau around the core.
	float hill_scale;
	float hill_height;
	float cliff_amount;
	float canyon_amount;
	float water_level;
	float plateau_height;
	float dig_limit;
	float ore_richness; // 0 = no ore; 1 = wide, frequent veins.
	float cocoon_size; // Cocoon radius as a share of half the map; 0 = none.
	uint tunnel_count;
	float tunnel_width;
	uint cave_count; // Shapes in cave_shapes; 0 = not the underground world.
	uint bedrock_border; // Underground: bedrock this many px in from the map's edge.
	float soft_dirt; // Underground: how much of the stone is soft dirt (0-1).
	float hard_rock; // Underground: how much is hard rock (0-1).
	float hardness_depth; // How strongly rock hardens with distance from the core.
	float region_size; // Surface: px per biome region (grid cell).
	uint region_side; // Surface: regions per side; 0 = not the surface world.
	uint site_count; // Surface: clearings in sites.
	float border_warp; // Surface: how far noise bends region borders (share of region_size).
	uint pad4;
	uint pad5;
} p;

// Surface: the two nearest regions at q (borders bent by noise) and how far q leans toward
// the second one (0 = deep inside the first, 0.5 = right on the border).
struct BiomeMix {
	uint a;
	uint b;
	float t;
};
// Width of the soft band either side of a border, in px.
const float BIOME_BLEND_PX = 10.0;

BiomeMix biome_mix(vec2 q) {
	float s = p.region_size;
	vec2 warp = vec2(fbm(q / (s * 0.6), p.seed + 3100u, 3), fbm(q / (s * 0.6) + 19.0, p.seed + 3200u, 3)) - 0.5;
	vec2 grain = vec2(fbm(q / 10.0, p.seed + 3300u, 2), fbm(q / 10.0 + 7.0, p.seed + 3400u, 2)) - 0.5;
	vec2 qw = q + warp * 2.5 * p.border_warp * s + grain * 6.0;
	ivec2 cell = ivec2(floor(qw / s));
	float d1 = 1.0e9;
	float d2 = 1.0e9;
	uint b1 = 0u;
	uint b2 = 0u;
	int side = int(p.region_side);
	for (int dy = -2; dy <= 2; dy++) {
		for (int dx = -2; dx <= 2; dx++) {
			ivec2 c = cell + ivec2(dx, dy);
			if (c.x < 0 || c.y < 0 || c.x >= side || c.y >= side) {
				continue;
			}
			Region r = regions[c.y * side + c.x];
			float d = distance(qw, r.pos);
			if (d < d1) {
				d2 = d1;
				b2 = b1;
				d1 = d;
				b1 = r.biome;
			} else if (d < d2) {
				d2 = d;
				b2 = r.biome;
			}
		}
	}
	BiomeMix m;
	m.a = b1;
	m.b = b2;
	m.t = b1 == b2 ? 0.0 : clamp(0.5 - (d2 - d1) / (2.0 * BIOME_BLEND_PX), 0.0, 0.5);
	return m;
}

// The land-shape numbers at q: TerrainSettings' scaled by the biome(s) there.
struct Land {
	float hill;
	float cliff;
	float canyon;
	float water;
};

Land land_at(vec2 q) {
	Land l;
	l.hill = p.hill_height;
	l.cliff = p.cliff_amount;
	l.canyon = p.canyon_amount;
	l.water = p.water_level;
	if (p.region_side > 0u) {
		BiomeMix m = biome_mix(q);
		Biome a = biomes[m.a];
		Biome b = biomes[m.b];
		l.hill *= mix(a.hill, b.hill, m.t);
		l.cliff = clamp(l.cliff * mix(a.cliff, b.cliff, m.t), 0.0, 1.0);
		l.canyon = clamp(l.canyon * mix(a.canyon, b.canyon, m.t), 0.0, 1.0);
		l.water = max(l.water + mix(a.water, b.water, m.t), 0.0);
	}
	return l;
}

// Underground: the kind of cave shape covering q (its edge roughened by noise), or -1 for rock.
// Ore deposits win over open ground.
int cave_at(vec2 q) {
	// Noise from -1 to 1 (value noise mostly sits in 0.2-0.8): a coarse wobble and fine grain.
	float coarse = clamp((fbm(q / 16.0, p.seed + 1300u, 3) - 0.5) * 2.6, -1.0, 1.0);
	float fine = clamp((fbm(q / 4.0, p.seed + 1400u, 2) - 0.5) * 2.6, -1.0, 1.0);
	float wobble = coarse * 0.8 + fine * 0.2;
	int found = -1;
	for (uint i = 0u; i < p.cave_count; i++) {
		CaveShape s = cave_shapes[i];
		vec2 ab = s.b - s.a;
		float t = clamp(dot(q - s.a, ab) / max(dot(ab, ab), 1e-4), 0.0, 1.0);
		float d = distance(q, s.a + ab * t) - s.radius;
		if (d - s.rough * wobble < 0.0) {
			if (s.kind == CAVE_ORE) {
				return int(CAVE_ORE);
			}
			found = int(CAVE_OPEN);
		}
	}
	return found;
}

// The cocoon's edge, as a distance from the core: a circle roughened by noise.
float cocoon_radius(vec2 q) {
	vec2 v = q - vec2(p.size) * 0.5;
	return cocoon_edge(v / max(length(v), 0.001), p.seed, float(p.size.x), p.cocoon_size);
}

// Ground height in levels at world position q, before the surface's clearings.
float land_height(vec2 q) {
	Land land = land_at(q);
	vec2 uv = q / p.hill_scale;
	// Rolling hills: few octaves keep the slopes gentle. Stretch the 0.2–0.8 range that
	// value noise mostly produces to the full height.
	float base = clamp((fbm(uv, p.seed + 500u, 3) - 0.2) / 0.6, 0.0, 1.0);
	float h = base * land.hill;

	// Cliffs: in some regions the hills become terraces, flat steps of one tier joined
	// by steep risers.
	float cliff_mask = fbm(uv * 0.5 + 7.0, p.seed + 600u, 2);
	float cliffs = land.cliff <= 0.0 ? 0.0 : smoothstep(1.0 - land.cliff, 1.0 - land.cliff + 0.08, cliff_mask);
	float step_h = h / TIER;
	float terraced = (floor(step_h) + smoothstep(0.8, 1.0, fract(step_h))) * TIER;
	h = mix(h, terraced, cliffs);

	// Canyons: narrow bands along the ridges of another noise, cut down with steep walls.
	float ridge = 1.0 - abs(fbm(uv * 0.6 + 31.0, p.seed + 700u, 2) * 2.0 - 1.0);
	float canyon_mask = fbm(uv * 0.4 + 57.0, p.seed + 800u, 2);
	float canyons = land.canyon <= 0.0 ? 0.0 : smoothstep(1.0 - land.canyon, 1.0 - land.canyon + 0.1, canyon_mask);
	h -= smoothstep(0.92, 0.96, ridge) * canyons * land.hill * 0.6;

	// A flat plateau around the core, blended into the land.
	float d = distance(q, vec2(p.size) * 0.5);
	float plateau = 1.0 - smoothstep(p.clear_radius * 0.8, p.clear_radius * 1.6, d);
	h = mix(h, p.plateau_height * p.hill_height, plateau);
	// Inside the cocoon the land is nearly flat, so tunnels never cross cliffs.
	if (p.cocoon_size > 0.0) {
		float inside = 1.0 - smoothstep(cocoon_radius(q) - 12.0, cocoon_radius(q), d);
		h = mix(h, p.plateau_height * p.hill_height, 0.85 * inside);
	}
	return max(h, 0.0);
}

// Surface: how far past its rim a clearing flattens the land (× its radius).
const float SITE_FLATTEN = 2.2;

// Ground height in levels at q: the land, flattened round each nest and den clearing to the
// height at its middle (kept above the water there), so every structure stands on flat, dry
// ground.
float height_at(vec2 q) {
	float h = land_height(q);
	for (uint i = 0u; i < p.site_count; i++) {
		Site s = sites[i];
		float d = distance(q, s.pos);
		if (d >= s.radius * SITE_FLATTEN) {
			continue;
		}
		Land land = land_at(s.pos);
		float target = max(land_height(s.pos), (land.water + 0.08) * land.hill);
		h = mix(h, target, 1.0 - smoothstep(s.radius, s.radius * SITE_FLATTEN, d));
	}
	return h;
}

float tunnel_angle(uint i, float d) {
	return tunnel_angle(i, d, p.seed, p.tunnel_count);
}

// Bedrock lining along each tunnel's walls, in pixels (user, 2026-12-14): nothing digs out of
// a tunnel or widens it, and flyers must follow it.
const float TUNNEL_LINING = 2.0;

// How far q lies sideways from the nearest enemy tunnel's center line, in pixels. Each tunnel
// runs outward from the hollow; the sideways distance is corrected for how steeply it swings,
// so a tunnel keeps its full width where it runs across instead of outward.
float tunnel_side(vec2 q) {
	vec2 v = q - vec2(p.size) * 0.5;
	float d = length(v);
	float angle = atan(v.y, v.x);
	float nearest = 1.0e9;
	for (uint i = 0u; i < p.tunnel_count; i++) {
		float center = tunnel_angle(i, d);
		float swing = d * (tunnel_angle(i, d + 1.0) - tunnel_angle(i, d - 1.0)) * 0.5;
		float diff = mod(angle - center + 3.14159265, 6.2831853) - 3.14159265;
		nearest = min(nearest, abs(diff) * d / sqrt(1.0 + swing * swing));
	}
	return nearest;
}

// Underground: the hardness of stone at q, d px from the center (DESIGN.md "Hardness tiers"):
// broad patches from noise with a rough edge, harder the farther from the core, so the shell
// round the hollow is mostly soft and the far reaches mostly hard rock.
uint hardness_at(vec2 q, float d, float soft_dirt, float hard_rock) {
	float raw = fbm(q / 40.0, p.seed + 2100u, 4) * 0.85 + fbm(q / 6.0, p.seed + 2200u, 2) * 0.15;
	float patches = clamp(0.5 + (raw - 0.5) * 2.2, 0.0, 1.0); // fbm sits near 0.5: stretch it.
	float depth = clamp(d / (0.5 * float(p.size.x)), 0.0, 1.0);
	float score = patches + p.hardness_depth * (depth - 0.5);
	if (score > 0.5 + (1.0 - hard_rock) * 0.3) {
		return HARD_ROCK;
	}
	if (score < 0.5 - (1.0 - soft_dirt) * 0.3) {
		return HARD_DIRT;
	}
	return HARD_STONE;
}

void main() {
	ivec2 g = ivec2(gl_GlobalInvocationID.xy);
	if (g.x >= p.size.x || g.y >= p.size.y) {
		return;
	}
	vec2 q = vec2(g);
	float h = height_at(q);
	float slope = max(abs(height_at(q + vec2(1.0, 0.0)) - h), abs(height_at(q + vec2(0.0, 1.0)) - h));
	float rel = h / max(p.hill_height, 0.001); // 0 = lowest, 1 = highest hills.
	float d = distance(q, vec2(p.size) * 0.5);

	vec2 uv = q / p.noise_scale;
	float rock = fbm(uv, p.seed, 5);
	float wet = fbm(uv * 0.8 + 51.0, p.seed + 23u, 5);
	float veg = fbm(uv * 1.3 + 17.0, p.seed + 11u, 5);
	float gas = fbm(uv * 2.0 + 91.0, p.seed + 37u, 5);

	uint m = M_EMPTY;
	if (rel < p.water_level) {
		m = M_WATER; // Basins below the water table.
	} else if (rock > 0.66 || (rel > 0.75 && rock > 0.55) || (slope > 0.9 && rock > 0.45)) {
		m = M_STONE; // Outcrops, more on high ground and steep slopes.
		// Ore veins: thin bands along the ridges of a noise, only inside stone.
		float vein = 1.0 - abs(fbm(uv * 1.5 + 73.0, p.seed + 61u, 3) * 2.0 - 1.0);
		if (p.ore_richness > 0.0 && vein > 1.0 - 0.12 * p.ore_richness) {
			m = M_ORE;
		}
	} else if (rel < p.water_level + 0.12 && wet < 0.3) {
		m = M_OIL; // Seeps in the lowlands.
	} else if (rel < 0.4 && gas > 0.72) {
		m = M_POISON; // Heavy gas collects in valleys.
	} else if (gas < 0.22) {
		m = M_EXPLOSIVE;
	} else if (veg > 0.55 && rel > p.water_level + 0.05) {
		m = M_GRASS;
	}

	// Surface: the biome decides; see surface_material.
	uint biome = BIOME_CLASSIC;
	float soft_dirt = p.soft_dirt;
	float hard_rock = p.hard_rock;
	if (p.region_side > 0u) {
		BiomeMix bm = biome_mix(q);
		Biome a = biomes[bm.a];
		Biome b = biomes[bm.b];
		Land land = land_at(q);
		float rel_land = h / max(land.hill, 0.001);
		float rock_amount = mix(a.rock_amount, b.rock_amount, bm.t);
		float ridge_amount = mix(a.ridge, b.ridge, bm.t);
		float veg_amount = mix(a.veg, b.veg, bm.t);
		float ore = p.ore_richness * mix(a.ore, b.ore, bm.t);
		soft_dirt = mix(a.soft, b.soft, bm.t);
		hard_rock = mix(a.hard, b.hard, bm.t);
		// Pixel-art borders: each pixel in the soft band takes one of the two biomes, dithered.
		biome = rand01(hash3(uint(g.x), uint(g.y), p.seed + 4100u)) < bm.t ? bm.b : bm.a;

		// Rock: small outcrops, big massifs, long ridges broken by gaps (chokepoints), and
		// steep slopes; none on the core's plateau.
		float ridge_noise = 1.0 - abs(fbm(q / (p.region_size * 0.9), p.seed + 3500u, 3) * 2.0 - 1.0);
		float gaps = fbm(q / 36.0, p.seed + 3600u, 3);
		float massif = fbm(q / 90.0, p.seed + 3700u, 4);
		// Outcrops from a smoother noise than the classic map's, so they come as solid lumps.
		float outcrop = fbm(q / 16.0, p.seed + 3800u, 3);
		bool rocky = outcrop > 0.72 - 0.14 * rock_amount
			|| massif > 0.72 - 0.1 * rock_amount
			|| (ridge_noise > 1.0 - 0.06 * ridge_amount && gaps > 0.44)
			|| (slope > 0.9 && rock > 0.55 - 0.1 * rock_amount);
		rocky = rocky && d > p.clear_radius * 1.4;
		// Ore in long, thin veins through the rock (the classic map's fine veins break into dots).
		float vein = 1.0 - abs(fbm(q / 28.0 + 73.0, p.seed + 61u, 3) * 2.0 - 1.0);

		m = M_EMPTY;
		if (rel_land < land.water) {
			m = M_WATER;
		} else if (rocky) {
			m = ore > 0.0 && vein > 1.0 - 0.09 * ore ? M_ORE : M_STONE;
		} else if (rel_land < land.water + 0.1 && wet < 0.25) {
			m = M_OIL; // Seeps in the lowlands.
		} else if (veg > 0.8 - 0.3 * veg_amount) {
			m = M_GRASS;
		}
		// Clearings for nests and dens: open ground.
		for (uint i = 0u; i < p.site_count; i++) {
			if (distance(q, sites[i].pos) < sites[i].radius) {
				m = M_EMPTY;
			}
		}
	}

	if (p.cocoon_size > 0.0 && d < cocoon_radius(q)) {
		// The cocoon: solid stone with ore veins, cut by the enemy tunnels, which are lined
		// with bedrock (the hollow, cleared below, opens their inner ends).
		float vein = 1.0 - abs(fbm(uv * 1.5 + 73.0, p.seed + 61u, 3) * 2.0 - 1.0);
		float side = tunnel_side(q);
		if (side < p.tunnel_width * 0.5) {
			m = M_EMPTY;
		} else if (side < p.tunnel_width * 0.5 + TUNNEL_LINING) {
			m = M_BEDROCK;
		} else if (p.ore_richness > 0.0 && vein > 1.0 - 0.12 * p.ore_richness) {
			m = M_ORE;
		} else {
			m = M_STONE;
		}
	}
	if (p.cave_count > 0u) {
		// Underground: rock with ore veins everywhere but the caves, the hollow and its ore.
		int cave = cave_at(q);
		float vein = 1.0 - abs(fbm(uv * 1.5 + 73.0, p.seed + 61u, 3) * 2.0 - 1.0);
		bool rock = cave < 0 && d >= p.clear_radius;
		if (cave == int(CAVE_ORE)) {
			m = M_ORE;
		} else if (d < p.clear_radius) {
			m = M_EMPTY;
		} else if (rock && p.ore_richness > 0.0 && vein > 1.0 - 0.12 * p.ore_richness) {
			m = M_ORE;
		} else if (rock) {
			m = M_STONE;
		} else if (m == M_STONE || m == M_ORE) {
			m = M_EMPTY; // The floor of a cave keeps its liquids, gases and moss, not outcrops.
		}
		ivec2 border = min(g, p.size - 1 - g);
		if (min(border.x, border.y) < int(p.bedrock_border)) {
			m = M_BEDROCK;
		}
		if (d < p.core_radius) {
			m = M_CORE;
		}
	} else if (d < p.core_radius) {
		m = M_CORE;
	} else if (d < p.clear_radius) {
		m = M_EMPTY;
	}
	uint shade = hash3(uint(g.x), uint(g.y), p.seed + 999u) & 0xFFu;
	uint cell = make_cell(m, 0u, shade);
	if (m == M_STONE && (p.cave_count > 0u || p.region_side > 0u)) {
		cell = with_hardness(cell, hardness_at(q, d, soft_dirt, hard_rock));
	}
	imageStore(world, g, uvec4(cell));
	imageStore(biome_out, g, uvec4(biome));
	imageStore(height_out, g, vec4(h, max(h - p.dig_limit, 0.0), 0.0, 0.0));
}
