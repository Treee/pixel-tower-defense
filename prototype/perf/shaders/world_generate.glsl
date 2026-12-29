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
#include "deco.glslinc"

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
// Each pixel's floor decoration (deco.glslinc; DECO_NONE off the surface world).
layout(set = 0, binding = 7, r8ui) uniform restrict writeonly uimage2D deco_out;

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

// Bare ground round lava pools, in px (phase 3): nothing next to lava catches fire at the start.
const int LAVA_RIM = 3;

// Surface trees (phase 3): one candidate trunk per TREE_CELL px cell, at a random spot, kept
// with a chance of [param amount] (the biome's trees) inside groves (broad noise), so forests
// come as stands with glades between. True when q is inside a trunk.
const float TREE_CELL = 6.0;
bool tree_at(vec2 q, float amount) {
	if (amount <= 0.0) {
		return false;
	}
	ivec2 cell = ivec2(floor(q / TREE_CELL));
	for (int dy = -1; dy <= 1; dy++) {
		for (int dx = -1; dx <= 1; dx++) {
			ivec2 c = cell + ivec2(dx, dy);
			uint h = hash3(uint(c.x), uint(c.y), p.seed + 5100u);
			vec2 at = (vec2(c) + 0.2 + 0.6 * vec2(rand01(h), rand01(hash(h + 1u)))) * TREE_CELL;
			float grove = smoothstep(0.38, 0.6, fbm(at / 40.0, p.seed + 5200u, 3));
			if (rand01(hash(h + 2u)) >= amount * grove * 0.8) {
				continue;
			}
			float radius = 0.9 + 0.9 * rand01(hash(h + 3u));
			if (distance(q + 0.5, at) < radius) {
				return true;
			}
		}
	}
	return false;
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

// Surface rock at q: small outcrops, big massifs, long ridges broken by gaps (chokepoints), and
// steep slopes; none on the core's plateau. [param rock] is the classic rock noise at q.
bool rocky_from(vec2 q, float slope, float rock, float rock_amount, float ridge_amount, float d) {
	float ridge_noise = 1.0 - abs(fbm(q / (p.region_size * 0.9), p.seed + 3500u, 3) * 2.0 - 1.0);
	float gaps = fbm(q / 36.0, p.seed + 3600u, 3);
	float massif = fbm(q / 90.0, p.seed + 3700u, 4);
	// Outcrops from a smoother noise than the classic map's, so they come as solid lumps.
	float outcrop = fbm(q / 16.0, p.seed + 3800u, 3);
	bool rocky = outcrop > 0.72 - 0.14 * rock_amount
		|| massif > 0.72 - 0.1 * rock_amount
		|| (ridge_noise > 1.0 - 0.06 * ridge_amount && gaps > 0.44)
		|| (slope > 0.9 && rock > 0.55 - 0.1 * rock_amount);
	return rocky && d > p.clear_radius * 1.4;
}

// Surface: whether q is solid rock above the water (what main makes stone or ore there).
bool solid_rock_at(vec2 q) {
	BiomeMix bm = biome_mix(q);
	Biome a = biomes[bm.a];
	Biome b = biomes[bm.b];
	float h = height_at(q);
	Land land = land_at(q);
	if (h / max(land.hill, 0.001) < land.water) {
		return false;
	}
	float slope = max(abs(height_at(q + vec2(1.0, 0.0)) - h), abs(height_at(q + vec2(0.0, 1.0)) - h));
	float rock = fbm(q / p.noise_scale, p.seed, 5);
	return rocky_from(q, slope, rock, mix(a.rock_amount, b.rock_amount, bm.t), mix(a.ridge, b.ridge, bm.t),
		distance(q, vec2(p.size) * 0.5));
}

// ---- Hazard pockets (surface world phase 5; DESIGN.md "Phase 5 decisions") ----
// One candidate per POCKET_CELL square, its middle kept POCKET_MARGIN px from the cell's edge so a
// pocket and its hint never spill into the next cell (a pixel only looks at its own cell).
// A rock pocket is a cavity of radius r inside a POCKET_SHELL px shell of solid rock (both forced
// to stone), stained over the whole patch; a floor pocket is the open floor within r, with a
// stain POCKET_STAIN px further out. In the middle of each is a vent
// (deco.glslinc): it leaks from a floor pocket, and from a rock pocket once that is dug open.
// No tree stands within VENT_CLEAR px of a floor vent, so its crown never hides it.
const float POCKET_CELL = 56.0;
const float POCKET_MARGIN = 15.0;
const float POCKET_SHELL = 3.0;
const float POCKET_STAIN = 3.0;
const float VENT_CLEAR = 10.0; // VENT_RADIUS + the widest crown (canopy.glsl), rounded up.
const uint POCKET_NONE = 0u;
const uint POCKET_ROCK = 1u;
const uint POCKET_FLOOR = 2u;
struct Pocket {
	vec2 pos;
	float radius;
	uint place; // POCKET_NONE, POCKET_ROCK or POCKET_FLOOR.
	bool explosive; // Else poison.
};

// The pocket of q's cell (place POCKET_NONE when the cell has none).
Pocket pocket_of(vec2 q) {
	Pocket pk;
	pk.place = POCKET_NONE;
	pk.explosive = false;
	pk.radius = 0.0;
	ivec2 cell = ivec2(floor(q / POCKET_CELL));
	uint h = hash3(uint(cell.x), uint(cell.y), p.seed + 6100u);
	pk.pos = (vec2(cell) + vec2(rand01(h), rand01(hash(h + 1u))) * (1.0 - 2.0 * POCKET_MARGIN / POCKET_CELL))
		* POCKET_CELL + POCKET_MARGIN;
	pk.pos = floor(pk.pos) + 0.5; // On a pixel's middle, so every vent has the same shape.
	if (distance(q, pk.pos) > POCKET_MARGIN) {
		return pk; // Too far to be part of it: skip the costly checks.
	}
	BiomeMix bm = biome_mix(pk.pos);
	Biome own = biomes[bm.a];
	if (rand01(hash(h + 2u)) >= own.pockets) {
		return pk;
	}
	// Away from the core's plateau and the nest and den clearings.
	float d = distance(pk.pos, vec2(p.size) * 0.5);
	if (d < p.clear_radius * 2.5) {
		return pk;
	}
	for (uint i = 0u; i < p.site_count; i++) {
		if (distance(pk.pos, sites[i].pos) < sites[i].radius * SITE_FLATTEN + POCKET_MARGIN) {
			return pk;
		}
	}
	pk.explosive = rand01(hash(h + 3u)) < own.explosive;
	if (solid_rock_at(pk.pos)) {
		pk.radius = 3.0 + 3.0 * rand01(hash(h + 4u));
		// Solid rock all round the shell's outside, so forcing the shell to stone stays a lump of
		// the outcrop rather than a stone ring on open ground.
		for (int k = 0; k < 8; k++) {
			float ang = float(k) * 0.7854;
			if (!solid_rock_at(pk.pos + vec2(cos(ang), sin(ang)) * (pk.radius + POCKET_SHELL))) {
				return pk;
			}
		}
		pk.place = POCKET_ROCK;
		return pk;
	}
	// A floor pocket: dry ground, and none where lava (fire) could set it off at the start.
	Land land = land_at(pk.pos);
	if (height_at(pk.pos) / max(land.hill, 0.001) < land.water + 0.05 || uint(own.liquid + 0.5) == LIQUID_LAVA
			|| uint(biomes[bm.b].liquid + 0.5) == LIQUID_LAVA) {
		return pk;
	}
	pk.radius = 4.0 + 3.0 * rand01(hash(h + 4u));
	pk.place = POCKET_FLOOR;
	return pk;
}

// ---- Floor decoration (surface world phase 2) ----
// Noise stretched to roughly fill 0-1 (fbm sits near 0.5), so thresholds read as shares.
float patchy(vec2 q, float scale, uint s) {
	return clamp(0.5 + (fbm(q / scale, p.seed + s, 3) - 0.5) * 2.2, 0.0, 1.0);
}

// Distance in px to the nearest border of a Voronoi pattern with cells about [param scale] px
// wide: thin lines where it is small (cracks).
float voronoi_edge(vec2 q, float scale, uint s) {
	vec2 x = q / scale;
	ivec2 c = ivec2(floor(x));
	float f1 = 1.0e9;
	float f2 = 1.0e9;
	for (int dy = -1; dy <= 1; dy++) {
		for (int dx = -1; dx <= 1; dx++) {
			ivec2 n = c + ivec2(dx, dy);
			uint hh = hash3(uint(n.x + 8192), uint(n.y + 8192), p.seed + s);
			vec2 point = vec2(n) + vec2(rand01(hh), rand01(hash(hh)));
			float dd = distance(x, point);
			if (dd < f1) {
				f2 = f1;
				f1 = dd;
			} else if (dd < f2) {
				f2 = dd;
			}
		}
	}
	return (f2 - f1) * 0.5 * scale;
}

// Small stamped things (flowers, pebbles, mushrooms...): one candidate per DECO_CELL square at a
// random spot; a pixel looks at its own cell and the eight around it, since stamps spill over.
const int DECO_CELL = 6;

// The variant + 1 of stamp [param kind] at offset [param o] from its anchor (0 = not covered);
// [param h] is the stamp's own dice (shape and color).
uint stamp_at(uint kind, ivec2 o, uint h) {
	bool big = (h & 1u) != 0u;
	if (kind == DECO_FLOWER) {
		uint petal = (h >> 4) % 5u;
		if (o == ivec2(0)) return big ? 8u : petal + 1u;
		return big && abs(o.x) + abs(o.y) == 1 ? petal + 1u : 0u;
	}
	if (kind == DECO_TUFT) {
		if (o == ivec2(0) || o == ivec2(0, -1)) return 2u;
		if (o == ivec2(-1, -1) || o == ivec2(1, -1) || (big && o == ivec2(0, -2))) return 1u;
		return 0u;
	}
	if (kind == DECO_PEBBLE) {
		if (!big) return o == ivec2(0) ? 1u : (o == ivec2(0, 1) ? 2u : 0u);
		if (o == ivec2(0)) return 3u;
		if (o == ivec2(1, 0) || o == ivec2(0, 1)) return 1u;
		return o == ivec2(1, 1) || o == ivec2(0, 2) || o == ivec2(1, 2) ? 2u : 0u;
	}
	if (kind == DECO_MUSHROOM) {
		uint cap = (h >> 4) & 1u;
		if (o == ivec2(0) || o == ivec2(1, 0) || (big && o == ivec2(-1, 0))) return cap + 1u;
		return o == ivec2(0, 1) ? 8u : 0u;
	}
	if (kind == DECO_FERN) {
		bool flip = ((h >> 5) & 1u) != 0u;
		int s = flip ? -1 : 1;
		if (o.x == 0 && o.y <= 0 && o.y >= -3) return 1u; // Stem.
		return o == ivec2(s, -1) || o == ivec2(-s, -2) || o == ivec2(s, -3) ? 1u : 0u;
	}
	if (kind == DECO_BONE) {
		ivec2 dir = big ? ivec2(1, 1) : ivec2(1, 0);
		ivec2 side = big ? ivec2(1, -1) : ivec2(0, 1);
		for (int k = 0; k <= 3; k++) {
			if (o == dir * k) return 1u;
		}
		return o == side || o == dir * 3 + side ? 1u : 0u;
	}
	if (kind == DECO_CINDER) {
		if (o == ivec2(0)) return 1u;
		return big && o == ivec2(1, 0) ? 2u : 0u;
	}
	return 0u;
}

// The stamps of each biome (up to three) and how likely a cell holds each.
void biome_stamps(uint biome, out uint kinds[3], out float chances[3]) {
	kinds = uint[3](DECO_NONE, DECO_NONE, DECO_NONE);
	chances = float[3](0.0, 0.0, 0.0);
	if (biome == BIOME_MEADOW) {
		kinds = uint[3](DECO_FLOWER, DECO_TUFT, DECO_PEBBLE);
		chances = float[3](0.22, 0.3, 0.08);
	} else if (biome == BIOME_FOREST) {
		kinds = uint[3](DECO_FERN, DECO_MUSHROOM, DECO_PEBBLE);
		chances = float[3](0.22, 0.07, 0.04);
	} else if (biome == BIOME_BADLANDS) {
		kinds = uint[3](DECO_PEBBLE, DECO_BONE, DECO_TUFT);
		chances = float[3](0.18, 0.035, 0.04);
	} else if (biome == BIOME_TUNDRA) {
		kinds = uint[3](DECO_PEBBLE, DECO_TUFT, DECO_NONE);
		chances = float[3](0.12, 0.08, 0.0);
	} else if (biome == BIOME_VOLCANIC) {
		kinds = uint[3](DECO_CINDER, DECO_PEBBLE, DECO_NONE);
		chances = float[3](0.35, 0.08, 0.0);
	}
}

uint stamped_deco(ivec2 g, uint biome) {
	uint kinds[3];
	float chances[3];
	biome_stamps(biome, kinds, chances);
	ivec2 cell = g / DECO_CELL;
	for (int dy = -1; dy <= 1; dy++) {
		for (int dx = -1; dx <= 1; dx++) {
			ivec2 c = cell + ivec2(dx, dy);
			uint h = hash3(uint(c.x + 4096), uint(c.y + 4096), p.seed + 5100u);
			float roll = rand01(h);
			uint kind = DECO_NONE;
			float total = 0.0;
			for (int k = 0; k < 3; k++) {
				total += chances[k];
				if (kind == DECO_NONE && roll < total) {
					kind = kinds[k];
				}
			}
			if (kind == DECO_NONE) {
				continue;
			}
			uint h2 = hash(h ^ 0x9E3779B9u);
			ivec2 anchor = c * DECO_CELL + 1 + ivec2(int(h2 % uint(DECO_CELL - 2)), int((h2 >> 8) % uint(DECO_CELL - 2)));
			uint v = stamp_at(kind, g - anchor, hash(h2));
			if (v > 0u) {
				return make_deco(kind, v - 1u);
			}
		}
	}
	return DECO_NONE;
}

// Patterns spread over the ground (clover, leaf litter, cracks, ripples, frost, ash...).
uint field_deco(ivec2 g, uint biome) {
	vec2 q = vec2(g);
	float dice = rand01(hash3(uint(g.x), uint(g.y), p.seed + 5200u));
	uint pick = hash3(uint(g.x), uint(g.y), p.seed + 5300u);
	if (biome == BIOME_MEADOW) {
		if (patchy(q, 14.0, 5400u) > 0.72 && dice < 0.55) return make_deco(DECO_CLOVER, 0u);
	} else if (biome == BIOME_FOREST) {
		float root = 1.0 - abs(fbm(q / 18.0, p.seed + 5500u, 3) * 2.0 - 1.0);
		if (root > 0.97 && patchy(q, 40.0, 5600u) > 0.45) return make_deco(DECO_ROOT, 0u);
		if (dice < 0.06 + 0.3 * smoothstep(0.4, 0.9, patchy(q, 20.0, 5700u))) return make_deco(DECO_LEAF, pick % 4u);
	} else if (biome == BIOME_BADLANDS) {
		vec2 jitter = vec2(fbm(q / 6.0, p.seed + 5800u, 2), fbm(q / 6.0 + 9.0, p.seed + 5900u, 2)) - 0.5;
		float cracked = patchy(q, 50.0, 6000u);
		if (cracked > 0.5 && voronoi_edge(q + jitter * 3.0, 10.0, 6100u) < 0.6) return make_deco(DECO_CRACK, 0u);
		if (cracked < 0.38) {
			float wave = fract(dot(q, vec2(0.8, 0.6)) / 4.5 + fbm(q / 24.0, p.seed + 6200u, 2) * 3.0);
			if (wave < 0.2) return make_deco(DECO_RIPPLE, 0u);
		}
	} else if (biome == BIOME_TUNDRA) {
		float drift = patchy(q, 30.0, 6300u);
		if (drift > 0.74) return make_deco(DECO_DRIFT, drift < 0.77 ? 1u : 0u);
		if (patchy(q, 22.0, 6400u) > 0.55 && dice < 0.6) return make_deco(DECO_FROST, 0u);
	} else if (biome == BIOME_VOLCANIC) {
		vec2 jitter = vec2(fbm(q / 6.0, p.seed + 6500u, 2), fbm(q / 6.0 + 9.0, p.seed + 6600u, 2)) - 0.5;
		// Glowing cracks: lava seams that run hot and cool along their length (heat noise), wider
		// where hotter, cooling toward the edge of their patch into dark crust.
		float seams = patchy(q, 60.0, 6700u);
		if (seams > 0.55) {
			float heat = patchy(q, 16.0, 7000u) * smoothstep(0.55, 0.75, seams);
			float width = 0.35 + 1.4 * heat;
			float edge = voronoi_edge(q + jitter * 3.0, 14.0, 6800u);
			if (edge < width) {
				float middle = 1.0 - edge / width; // 1 down the seam's middle: hottest.
				return make_deco(DECO_EMBER, uint(clamp(heat * 6.0 + middle * 2.0 - 0.5, 0.0, 7.0)));
			}
		}
		if (patchy(q, 26.0, 6900u) > 0.55 && dice < 0.7) return make_deco(DECO_ASH, pick % 2u);
	}
	return DECO_NONE;
}

// The decoration of floor pixel [param g] in [param biome]: stamps win over fields.
uint deco_at(ivec2 g, uint biome) {
	uint d = stamped_deco(g, biome);
	return d != DECO_NONE ? d : field_deco(g, biome);
}

// The deco of pixel [param g] (material [param m], deco so far [param deco]) near [param pk]:
// the vent in its middle, its pocket pixels (variant = how strongly the hint shows) and the
// stain round them. One whole patch with a slightly ragged edge (#42).
uint pocket_deco(ivec2 g, Pocket pk, uint m, uint deco) {
	float dist = distance(vec2(g) + 0.5, pk.pos);
	uint pocket_kind = pk.explosive ? DECO_POCKET_GAS : DECO_POCKET_POISON;
	uint stain_kind = pk.explosive ? DECO_STAIN_GAS : DECO_STAIN_POISON;
	float edge = dist + (value_noise(vec2(g), 3.0) - 0.5) * 2.5;
	uint v = 5u + (hash3(uint(g.x), uint(g.y), p.seed + 6300u) & 1u);
	bool floor_px = m == M_EMPTY || m == M_GRASS || m == M_BRUSH || m == M_SNOW || m == M_MUD;
	if (pk.place == POCKET_ROCK) {
		if (dist < VENT_RADIUS && m == M_STONE) {
			return make_vent(pk.explosive ? DECO_VENT_GAS : DECO_VENT_POISON, dist);
		}
		if (dist < pk.radius && m == M_STONE) {
			return make_deco(pocket_kind, v);
		}
		if (edge < pk.radius + POCKET_SHELL && (m == M_STONE || floor_px)) {
			return make_deco(stain_kind, v);
		}
		return deco;
	}
	if (!floor_px) {
		return deco;
	}
	if (dist < VENT_RADIUS) {
		return make_vent(pk.explosive ? DECO_VENT_GAS : DECO_VENT_POISON, dist);
	}
	if (dist < pk.radius) {
		return make_deco(pocket_kind, v);
	}
	if (edge < pk.radius + POCKET_STAIN) {
		return make_deco(stain_kind, v - 2u);
	}
	return deco;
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
	Pocket pocket;
	pocket.place = POCKET_NONE;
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

		bool rocky = rocky_from(q, slope, rock, rock_amount, ridge_amount, d);
		// Ore in long, thin veins through the rock (the classic map's fine veins break into dots).
		float vein = 1.0 - abs(fbm(q / 28.0 + 73.0, p.seed + 61u, 3) * 2.0 - 1.0);

		// Surface materials (phase 3): the pixel's own biome fills basins (water, ice or lava);
		// mud, snow, brush and trees by the blended amounts.
		Biome own = biomes[biome];
		uint liquid = uint(own.liquid + 0.5);
		// Lava fills a basin only where a lava biome is the pixel's own and the stronger side of
		// the blend; every pixel with a lava biome on either side keeps a bare rim round basins, so
		// no fire starts on its own when the map is made.
		bool lava_side = uint(a.liquid + 0.5) == LIQUID_LAVA || uint(b.liquid + 0.5) == LIQUID_LAVA;
		uint strong = uint(biomes[bm.t < 0.5 ? bm.a : bm.b].liquid + 0.5);
		if (liquid == LIQUID_LAVA && strong != LIQUID_LAVA) {
			liquid = LIQUID_WATER;
		}
		bool lava_rim = false;
		if (lava_side && rel_land >= land.water) {
			// Bare within LAVA_RIM px of a basin, however steep its edge; sampled at every pixel
			// distance, so a thin lava stream in a canyon isn't jumped over.
			for (int k = 0; k < 8 * LAVA_RIM && !lava_rim; k++) {
				vec2 o = vec2(cos(float(k % 8) * 0.7854), sin(float(k % 8) * 0.7854)) * float(k / 8 + 1);
				Land near = land_at(q + o);
				lava_rim = height_at(q + o) / max(near.hill, 0.001) < near.water;
			}
		}
		float mud_amount = mix(a.mud, b.mud, bm.t);
		float snow_amount = mix(a.snow, b.snow, bm.t);
		float brush_amount = mix(a.brush, b.brush, bm.t);
		float trees_amount = mix(a.trees, b.trees, bm.t);
		// 1 at the shore, 0 from 0.3 of the hill height above the water: mud keeps to lowlands.
		float lowness = clamp(1.0 - (rel_land - land.water) / 0.3, 0.0, 1.0);
		float mud_noise = fbm(q / 22.0, p.seed + 5300u, 3);
		float snow_noise = fbm(q / 30.0, p.seed + 5400u, 3);
		float brush_noise = fbm(q / 10.0, p.seed + 5500u, 3);

		m = M_EMPTY;
		if (rel_land < land.water) {
			m = liquid == LIQUID_ICE ? M_ICE : (liquid == LIQUID_LAVA ? M_LAVA : M_WATER);
		} else if (rocky) {
			m = ore > 0.0 && vein > 1.0 - 0.09 * ore ? M_ORE : M_STONE;
		} else if (lava_rim) {
			m = M_EMPTY; // Bare, scorched rims round lava: nothing there to catch fire.
		} else if (rel_land < land.water + 0.1 && wet < 0.25 && !lava_side) {
			m = M_OIL; // Seeps in the lowlands (none near lava: oil runs downhill into it and burns).
		} else if (mud_amount > 0.0 && mud_noise * 0.7 + lowness * 0.5 > 1.0 - 0.25 * mud_amount) {
			m = M_MUD;
		} else if (snow_amount > 0.0 && snow_noise > 1.0 - 0.75 * snow_amount) {
			m = M_SNOW;
		} else if (brush_amount > 0.0 && brush_noise > 1.0 - 0.35 * brush_amount) {
			m = M_BRUSH;
		} else if (veg > 0.8 - 0.3 * veg_amount) {
			m = M_GRASS;
		}
		bool open_floor = m == M_EMPTY || m == M_GRASS || m == M_BRUSH || m == M_SNOW || m == M_MUD;
		if (open_floor && d > p.clear_radius * 1.4 && !lava_rim && tree_at(q, trees_amount)) {
			m = M_WOOD;
		}
		// Clearings for nests and dens: open ground.
		for (uint i = 0u; i < p.site_count; i++) {
			if (distance(q, sites[i].pos) < sites[i].radius) {
				m = M_EMPTY;
			}
		}
		// Hazard pockets (phase 5): a sealed cavity in the rock, or gas under the open floor.
		pocket = pocket_of(q);
		if (pocket.place == POCKET_ROCK && distance(q + 0.5, pocket.pos) < pocket.radius + POCKET_SHELL) {
			m = M_STONE;
		}
		if (pocket.place == POCKET_FLOOR) {
			float to_vent = distance(q + 0.5, pocket.pos);
			if (to_vent < VENT_RADIUS || (to_vent < VENT_CLEAR && m == M_WOOD)) {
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
	uint deco = DECO_NONE;
	if (biome != BIOME_CLASSIC && (m == M_EMPTY || m == M_GRASS) && d > p.core_radius + 3.0) {
		deco = deco_at(g, biome);
	}
	if (pocket.place != POCKET_NONE) {
		deco = pocket_deco(g, pocket, m, deco);
	}
	imageStore(world, g, uvec4(cell));
	imageStore(biome_out, g, uvec4(biome));
	imageStore(deco_out, g, uvec4(deco));
	imageStore(height_out, g, vec4(h, max(h - p.dig_limit, 0.0), 0.0, 0.0));
}
