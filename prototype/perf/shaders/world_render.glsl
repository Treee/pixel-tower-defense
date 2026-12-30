#[compute]
#version 450
// Turns world cells into colors for display. Agents draw on top afterwards.
#include "common.glslinc"
#include "biome.glslinc"
#include "deco.glslinc"

layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0, r32ui) uniform restrict readonly uimage2D world;
layout(set = 0, binding = 1, r32f) uniform restrict readonly image2D dist;
layout(set = 0, binding = 2, rgba8) uniform restrict writeonly image2D color_out;
layout(set = 0, binding = 3, rg32f) uniform restrict readonly image2D height;
// Fog of war: bit 0 of vis = ground visible now. memory keeps the last-seen terrain colors;
// its alpha marks explored pixels.
layout(set = 0, binding = 4, r32ui) uniform restrict readonly uimage2D vis;
layout(set = 0, binding = 5, rgba8) uniform restrict image2D memory;
// The surface world's biomes: each pixel's id (BIOME_CLASSIC = the classic palette) and the
// table (BiomeCatalog).
layout(set = 0, binding = 6, r8ui) uniform restrict readonly uimage2D biome_ids;
layout(set = 0, binding = 7, std430) restrict readonly buffer Biomes {
	Biome biomes[];
};
// Floor decoration (deco.glslinc), drawn on empty ground and grass only.
layout(set = 0, binding = 8, r8ui) uniform restrict readonly uimage2D deco_ids;

layout(push_constant, std430) uniform Params {
	ivec2 size;
	uint cell_px;
	uint show_flow;
	uint frame;
	float collect_radius; // Core auto-collect area outline; 0 = none.
	float hill_height; // For tinting the ground by height.
	uint show_contours;
	vec2 preview_pos; // Placement preview: where the turret would stand.
	float preview_range; // Its base range.
	uint preview_mode; // 0 none, 1 needs line of sight, 2 ignores it (lobbed), 3 flat range.
	uint lit; // 1 = the lighting pass shades the terrain, so skip the simple hill shading here.
	uint hide_unexplored; // 1 = never-seen ground is black; 0 = the map is known (shown dim).
	float time; // Real seconds (wraps every hour): ore twinkles run on it.
	uint pad2;
	vec4 core_color; // rgb: the core's color, the player's pick (GpuWorld.core_color).
} p;

float height_at(ivec2 q) {
	return imageLoad(height, clamp(q, ivec2(0), p.size - 1)).r;
}
bool blocks_sight(ivec2 q) {
	return is_opaque(mat_of(imageLoad(world, clamp(q, ivec2(0), p.size - 1)).r));
}
#include "sight.glslinc"

// Placement preview: what the turret could hit keeps its color (range changes with each pixel's
// tier), everything else dims, and what is within reach but hidden behind a hill dims more.
// It only ever darkens, so the lighting pass can't blow it out at night (user, 2026-12-22: it
// used to brighten the reach, near white over a glowing base).
vec3 preview_tint(vec3 col, ivec2 g) {
	vec2 q = vec2(g) + 0.5;
	float d = distance(q, p.preview_pos);
	float factor = p.preview_mode == 3u ? 1.0 : high_ground_factor(height_at(ivec2(p.preview_pos)), height_at(g));
	float range = p.preview_range * factor;
	if (d > range) {
		return col * 0.78;
	}
	bool seen = p.preview_mode != 1u || can_see(p.preview_pos, q, TARGET_HEIGHT);
	if (!seen) {
		return col * 0.5;
	}
	return d > range - 1.0 ? mix(col, vec3(0.95, 0.9, 0.75), 0.35) : col; // Edge line.
}

// Ore glints: now and then an ore pixel, in rock or loose on the ground, twinkles for
// SPARKLE_SECONDS: a bright center and, around its peak, a small cross.
// How long one twinkle lasts, in real seconds (user, 2026-12-14: slow, not rain; real time
// so it looks the same at any frame rate and game speed, and keeps going while paused).
const float SPARKLE_SECONDS = 1.2;
// Chance per ore pixel per twinkle slot: the share of ore twinkling at any moment.
const float SPARKLE_CHANCE = 0.006;
const vec3 SPARKLE_COLOR = vec3(1.0, 0.95, 0.75);
// Twinkle strength in sight and out of sight (user, 2026-12-14: half of full, unseen 10% then 20%).
const float SPARKLE_STRENGTH = 0.5;
const float SPARKLE_UNSEEN = 0.2;

// How bright [param q]'s twinkle is right now (0 = none).
float sparkle_of(ivec2 q) {
	q = clamp(q, ivec2(0), p.size - 1);
	uint m = mat_of(imageLoad(world, q).r);
	if (m != M_ORE && m != M_ORE_BITS && m != M_ESSENCE) {
		return 0.0;
	}
	// Each pixel runs on its own offset, so twinkles don't start together.
	float t = p.time / SPARKLE_SECONDS + rand01(hash3(uint(q.x), uint(q.y), 51u));
	if (rand01(hash3(uint(q.x), uint(q.y), uint(t))) >= SPARKLE_CHANCE) {
		return 0.0;
	}
	float phase = fract(t);
	float s = sin(phase * 3.14159);
	return s * s; // Slow to fade in and out, brief at its peak.
}

// The twinkle at [param g]: its own, or the cross arm of a neighbor's (0-1).
float sparkle_near(ivec2 g) {
	float spark = sparkle_of(g);
	for (int k = 0; k < 4; k++) {
		ivec2 n = g + (k < 2 ? ivec2(k * 2 - 1, 0) : ivec2(0, k * 2 - 5));
		spark = max(spark, (sparkle_of(n) - 0.6) * 1.5);
	}
	return spark;
}

// Water (user, 2026-12-15): slow, soft ripples instead of per-frame noise, which flickered like
// static (worst at 3x). Two noise layers drift past each other on real time, so the water moves
// the same at any game speed (and keeps moving gently while paused); WATER_RIPPLE is how much the
// brightness varies.
const float WATER_RIPPLE = 0.08;
const float WATER_DRIFT = 0.6; // Pixels per real second.
vec3 water_color(vec2 at) {
	float t = p.time * WATER_DRIFT;
	float broad = value_noise(at + vec2(t, t * 0.4), 9.0);
	float fine = value_noise(at + vec2(-t * 0.7, t * 0.9) + 37.0, 4.0);
	float w = broad * 0.65 + fine * 0.35;
	// A faint light crest where both layers peak.
	float crest = smoothstep(0.72, 0.9, w);
	return PAL_WATER * (1.0 - WATER_RIPPLE * 0.5 + WATER_RIPPLE * w) + vec3(0.05, 0.07, 0.08) * crest;
}

// Ground, rock and grass of biome [param biome] (the classic palette for BIOME_CLASSIC).
vec3 soil_color(uint biome, float mottle) {
	if (biome == BIOME_CLASSIC) return mix(PAL_SOIL, PAL_SOIL_DRY, smoothstep(0.35, 0.85, mottle));
	return mix(biomes[biome].ground.rgb, biomes[biome].ground_alt.rgb, smoothstep(0.35, 0.85, mottle));
}
vec3 stone_color(uint biome, float mottle) {
	if (biome == BIOME_CLASSIC) return mix(PAL_STONE, PAL_STONE_COOL, smoothstep(0.3, 0.8, mottle));
	return mix(biomes[biome].rock.rgb, biomes[biome].rock_alt.rgb, smoothstep(0.3, 0.8, mottle));
}
vec3 grass_color(uint biome) {
	return biome == BIOME_CLASSIC ? PAL_GRASS : biomes[biome].grass.rgb;
}

// Muted colors (DESIGN.md palette rule: the floor stays low-contrast, enemies and buildings keep
// the strong colors).
const vec3 DECO_PETALS[5] = vec3[5](vec3(0.62, 0.42, 0.45), vec3(0.68, 0.62, 0.36),
	vec3(0.50, 0.45, 0.62), vec3(0.70, 0.68, 0.60), vec3(0.66, 0.48, 0.32));
const vec3 DECO_LEAVES[4] = vec3[4](vec3(0.30, 0.20, 0.11), vec3(0.38, 0.20, 0.10),
	vec3(0.40, 0.32, 0.14), vec3(0.13, 0.10, 0.07));
const vec3 DECO_BONE_COLOR = vec3(0.74, 0.70, 0.60);
const vec3 DECO_SNOW = vec3(0.80, 0.84, 0.88);
const vec3 DECO_ASH_COLOR = vec3(0.36, 0.35, 0.34);
// Glowing cracks by heat: cooled crust, dull red, orange, white-hot.
const vec3 DECO_CRUST = vec3(0.13, 0.06, 0.05);
const vec3 DECO_EMBER_DULL = vec3(0.45, 0.08, 0.03);
const vec3 DECO_EMBER_COLOR = vec3(0.88, 0.34, 0.08);
const vec3 DECO_EMBER_HOT = vec3(1.0, 0.82, 0.45);
// Hints (phase 5): dead grass over gas, a sickly stain over poison, a den's breathing glow; the
// chance per sealed pocket pixel and beat (0.4 s) of a pale wisp.
const vec3 DECO_DEAD_GRASS = vec3(0.78, 0.68, 0.30);
const vec3 DECO_SICKLY = vec3(0.66, 0.74, 0.36); // Toward the gas's own color: shows on grey rock; on grass the vent marks it.
const vec3 DECO_DEN_GLOW = vec3(0.62, 0.22, 0.50);
const float POCKET_WISP = 0.006;
const vec3 VENT_DARK = vec3(0.05, 0.04, 0.06);

// Floor pixel color [param floor_col] with decoration [param d] on it; [param glow] is set for
// deco that stays bright at night (ember cracks).
vec3 deco_color(uint d, vec3 floor_col, uint biome, float mottle, ivec2 g, out bool glow) {
	glow = false;
	uint kind = deco_kind(d);
	uint v = deco_variant(d);
	vec3 grass = grass_color(biome);
	if (kind == DECO_FLOWER) return mix(floor_col, v == 7u ? vec3(0.72, 0.62, 0.30) : DECO_PETALS[min(v, 4u)], 0.7);
	if (kind == DECO_TUFT) return mix(floor_col, grass * (v == 0u ? 1.2 : 0.78), 0.75);
	if (kind == DECO_PEBBLE) {
		vec3 stone = stone_color(biome, mottle);
		if (v == 1u) return floor_col * 0.7;
		return v == 2u ? stone * 1.2 : mix(floor_col, stone, 0.75);
	}
	if (kind == DECO_CLOVER) return mix(floor_col, grass * 1.05, 0.35);
	if (kind == DECO_LEAF) return mix(floor_col, DECO_LEAVES[min(v, 3u)], 0.6);
	if (kind == DECO_ROOT) return floor_col * vec3(0.62, 0.58, 0.52);
	if (kind == DECO_MUSHROOM) {
		if (v == 7u) return vec3(0.58, 0.54, 0.48);
		return v == 0u ? vec3(0.62, 0.52, 0.42) : vec3(0.55, 0.25, 0.20);
	}
	if (kind == DECO_FERN) return mix(floor_col, grass * 1.3, 0.7);
	if (kind == DECO_CRACK) return floor_col * 0.62;
	if (kind == DECO_RIPPLE) return floor_col * 1.12;
	if (kind == DECO_BONE) return mix(floor_col, DECO_BONE_COLOR, 0.8);
	if (kind == DECO_FROST) return mix(floor_col, vec3(0.78, 0.84, 0.88), 0.35);
	if (kind == DECO_DRIFT) return mix(floor_col, v == 0u ? DECO_SNOW : DECO_SNOW * 0.84, 0.85);
	if (kind == DECO_ASH) return mix(floor_col, DECO_ASH_COLOR * (v == 0u ? 1.0 : 1.25), 0.5);
	if (kind == DECO_CINDER) return v == 0u ? vec3(0.06, 0.05, 0.05) : vec3(0.35, 0.12, 0.06);
	if (kind == DECO_EMBER) {
		if (v < 2u) return mix(floor_col * 0.5, DECO_CRUST, 0.6); // Cooled: dark, no glow.
		float heat = float(v - 2u) / 5.0;
		vec3 lava = heat < 0.6 ? mix(DECO_EMBER_DULL, DECO_EMBER_COLOR, heat / 0.6)
			: mix(DECO_EMBER_COLOR, DECO_EMBER_HOT, (heat - 0.6) / 0.4);
		// Brightness drifts along the seams (moving noise), so the lava seems to flow.
		float flow = value_noise(vec2(g) + vec2(p.time * 3.0, p.time * 1.7), 9.0);
		glow = true;
		return lava * (0.6 + 0.55 * flow * (0.5 + heat));
	}
	if (kind == DECO_POCKET_GAS || kind == DECO_STAIN_GAS || kind == DECO_POCKET_POISON || kind == DECO_STAIN_POISON) {
		// Hints at a hazard pocket (phase 5): yellowed, dead ground over gas, a sickly green-grey
		// stain over poison; on rock a duller tint of the same. Sealed pockets let out a pale
		// wisp now and then.
		bool gas = kind == DECO_POCKET_GAS || kind == DECO_STAIN_GAS;
		float strength = float(v) / 7.0;
		vec3 tint = gas ? DECO_DEAD_GRASS : DECO_SICKLY;
		vec3 col = mix(floor_col, tint * (0.6 + 0.8 * dot(floor_col, vec3(0.33))), strength * 0.75);
		if (is_pocket_deco(kind) && v >= 3u) {
			uint beat = uint(p.time * 2.5);
			if (rand01(hash3(uint(g.x), uint(g.y), beat * 7u + 5u)) < POCKET_WISP * strength) {
				col = mix(col, gas ? vec3(0.85, 0.82, 0.62) : vec3(0.66, 0.76, 0.58), 0.55);
			}
		}
		return col;
	}
	if (is_vent_deco(kind)) {
		// A vent: a dark throat in a rim of its gas's color, which breathes slowly and shows at night.
		if (v == VENT_THROAT) return VENT_DARK;
		float breath = 0.5 + 0.5 * sin(p.time * 1.6);
		glow = true;
		return (kind == DECO_VENT_GAS ? PAL_EXPLOSIVE : PAL_POISON) * (0.95 + 0.25 * breath);
	}
	if (kind == DECO_DEN_CRACK) {
		// Cracks round a den: dark, and while it sleeps a slow, faint glow breathing in them.
		float depth = float(v & 3u) / 3.0;
		vec3 dark = floor_col * (0.7 - 0.25 * depth);
		if (v < 4u) return dark;
		float phase = rand01(hash3(uint(g.x) / 6u, uint(g.y) / 6u, 91u)) * 0.6;
		float pulse = 0.5 + 0.5 * sin(p.time * 1.3 + phase);
		glow = pulse > 0.6;
		return mix(dark, DECO_DEN_GLOW, (0.25 + 0.45 * depth) * pulse);
	}
	if (kind == DECO_SCORCH) {
		// Darker while fresh (variant 7), with a patchy grain.
		float strength = float(v) / 7.0 * (0.75 + 0.25 * rand01(hash3(uint(g.x), uint(g.y), 77u)));
		return floor_col * (1.0 - 0.55 * strength);
	}
	return floor_col;
}

// Lava: hot and cooler streams drifting slowly, a dark crust where it has cooled (no glow there).
const vec3 PAL_LAVA_DULL = vec3(0.55, 0.08, 0.02);
const vec3 PAL_LAVA_HOT = vec3(1.0, 0.55, 0.1);
const vec3 PAL_LAVA_CRUST = vec3(0.12, 0.05, 0.04);
const float LAVA_CRUST = 0.25;
float lava_flow(vec2 at) {
	return value_noise(at + vec2(p.time * 2.0, p.time * 1.2), 7.0);
}
vec3 lava_color(vec2 at) {
	float flow = lava_flow(at);
	return flow < LAVA_CRUST ? PAL_LAVA_CRUST : mix(PAL_LAVA_DULL, PAL_LAVA_HOT, (flow - LAVA_CRUST) / (1.0 - LAVA_CRUST));
}

// Colors come from the palette in common.glslinc and the pixel's biome; [param mottle] is broad
// value noise (0-1) that varies soil and rock in patches; [param at] is the pixel (for water's
// ripples).
// [param element]: whose blast or smoke it is (blast_element_of), for its color.
vec3 material_color(uint m, uint life, float shade, uint flicker, float mottle, vec2 at, uint biome, uint element) {
	vec3 soil = soil_color(biome, mottle);
	if (m == M_STONE) return stone_color(biome, mottle);
	// Piles (life = units) get lighter and warmer as they grow: 1 unit plain, 255 the brightest.
	float pile = clamp(log2(float(max(life, 1u))) / 8.0, 0.0, 1.0);
	if (m == M_RUBBLE) return mix(PAL_RUBBLE_LO, PAL_RUBBLE_HI, pile);
	if (m == M_ORE_BITS) return mix(PAL_BITS_LO, PAL_BITS_HI, pile);
	if (m == M_ESSENCE) return mix(PAL_ESSENCE_LO, PAL_ESSENCE_HI, pile);
	if (m == M_GRASS) return grass_color(biome) * (0.85 + 0.3 * mottle);
	if (m == M_WATER) return water_color(at);
	if (m == M_OIL) return PAL_OIL;
	if (m == M_ACID) return mix(vec3(0.25, 0.75, 0.1), vec3(0.6, 1.0, 0.3), rand01(flicker) * 0.5) * (0.55 + 0.45 * min(float(life) / 60.0, 1.0));
	if (m == M_FIRE) return mix(vec3(0.9, 0.25, 0.05), vec3(1.0, 0.85, 0.3), rand01(flicker)) * (0.6 + 0.4 * min(float(life) / 30.0, 1.0));
	if (m == M_POISON) return mix(soil, PAL_POISON, 0.55);
	if (m == M_EXPLOSIVE) return mix(soil, PAL_EXPLOSIVE, 0.5);
	if (m == M_BLAST) return element == 0u ? vec3(1.0, 0.95, 0.75) : mix(vec3(1.0), ELEMENT_TINT[element], 0.75);
	if (m == M_WALL) return PAL_WALL;
	if (m == M_BEDROCK) return PAL_BEDROCK * (0.9 + 0.2 * mottle);
	if (m == M_CORE) return p.core_color.rgb;
	if (m == M_SMOKE) return mix(soil, element == 0u ? PAL_SMOKE : ELEMENT_TINT[element], 0.6);
	if (m == M_ORE) return PAL_ORE + 0.15 * step(0.4, shade); // Copper with glints.
	// Surface materials (phase 3).
	if (m == M_WOOD) return mix(PAL_BARK, PAL_BARK_LIGHT, step(0.15, shade)) * (0.9 + 0.2 * mottle);
	if (m == M_BRUSH) {
		vec3 straw = biome == BIOME_CLASSIC ? PAL_STRAW : mix(grass_color(biome), PAL_STRAW, 0.6);
		return straw * (0.8 + 0.3 * mottle) * (shade > 0.2 ? 1.15 : 0.95); // Lighter blades.
	}
	if (m == M_MUD) return mix(mix(soil * 0.6, PAL_MUD, 0.6), PAL_MUD_WET, smoothstep(0.6, 0.8, mottle) * 0.6);
	if (m == M_ICE) return mix(PAL_ICE, PAL_ICE_LIGHT, mottle) + (shade > 0.45 ? 0.08 : 0.0);
	if (m == M_SNOW) return PAL_SNOW * (0.92 + 0.1 * mottle) + shade * 0.04;
	if (m == M_LAVA) return lava_color(at);
	return soil;
}

void main() {
	ivec2 g = ivec2(gl_GlobalInvocationID.xy);
	if (g.x >= p.size.x || g.y >= p.size.y) {
		return;
	}
	uint c = imageLoad(world, g).r;
	float shade = float(shade_of(c)) / 255.0 - 0.5;
	uint flicker = hash3(uint(g.x), uint(g.y), p.frame);
	uint m = mat_of(c);
	float mottle = value_noise(vec2(g), 14.0);
	uint biome = imageLoad(biome_ids, g).r;
	if (biome != BIOME_CLASSIC && biome >= uint(biomes.length())) {
		biome = BIOME_CLASSIC;
	}
	vec3 col = material_color(m, life_of(c), shade, flicker, mottle, vec2(g), biome, blast_element_of(c));
	uint hard = hardness_of(c);
	if (biome == BIOME_CLASSIC) {
		if (hard == HARD_DIRT) {
			col = mix(PAL_DIRT, PAL_SOIL_DRY, smoothstep(0.3, 0.8, mottle) * 0.5); // Crumbly, warm.
		} else if (hard == HARD_ROCK) {
			col = shade > 0.42 ? PAL_HARD_FLECK : mix(PAL_HARD, PAL_STONE_COOL * 0.8, smoothstep(0.3, 0.8, mottle) * 0.4);
		}
	} else if (hard == HARD_DIRT) {
		// Soft dirt: between the biome's ground and rock, warmer.
		col = mix(biomes[biome].ground_alt.rgb, biomes[biome].rock.rgb, 0.45) * vec3(1.08, 1.0, 0.92);
	} else if (hard == HARD_ROCK) {
		// Hard rock: the biome's rock darker, with pale crystal flecks.
		col = shade > 0.42 ? mix(biomes[biome].rock.rgb, vec3(0.85), 0.45) : biomes[biome].rock_alt.rgb * 0.72;
	}
	bool deco_glow = false;
	uint deco = imageLoad(deco_ids, g).r;
	uint dk = deco_kind(deco);
	if (is_vent_deco(dk) && (m == M_STONE || m == M_ORE)) {
		// Still sealed in rock: only the pocket's stain shows.
		dk = dk == DECO_VENT_GAS ? DECO_STAIN_GAS : DECO_STAIN_POISON;
		deco = make_deco(dk, 6u);
	}
	bool hint_ground = m == M_BRUSH || m == M_SNOW || m == M_MUD || m == M_STONE || m == M_ORE;
	if (((m == M_EMPTY || m == M_GRASS) && dk != DECO_NONE)
			|| (hint_ground && (is_pocket_deco(dk) || is_stain_deco(dk) || (dk == DECO_DEN_CRACK && m != M_STONE && m != M_ORE)))) {
		col = deco_color(deco, col, biome, mottle, g, deco_glow);
	} else if (is_vent_deco(dk) && is_gas(m)) {
		col = mix(deco_color(deco, col, biome, mottle, g, deco_glow), col, 0.45); // Seen through its own gas.
	}
	col *= 1.0 + shade * 0.15;

	// Stone and ore marked for mining: warm diagonal stripes.
	if (is_marked(c) && is_wearable(m) && (g.x + g.y) % 4 < 2) {
		col = mix(col, PAL_MARK, 0.4);
	}
	// Rock being dug: dark cracks spread over it as it wears (rock_wear).
	if (is_wearable(m) && life_of(c) > 0u
			&& rand01(hash3(uint(g.x), uint(g.y), 31u)) < rock_wear(c) * 0.8) {
		col *= 0.55;
	}
	// Terrain: lit, the lighting pass shows height in depth (terraces, 2026-12-23) and this only
	// adds a light tint by height. Unlit, the map is drawn flat (user, 2026-12-23).
	float h = height_at(g);
	if (p.lit != 0u && (m == M_EMPTY || m == M_GRASS || m == M_BRUSH || m == M_MUD || is_debris(m))) {
		float rel = clamp(h / max(p.hill_height, 0.001), 0.0, 1.5);
		col = mix(col * 0.8, col * 1.2, rel);
	}
	if (!is_liquid(m) && !is_gas(m)) {
		// Contour line where the tier changes.
		if (p.show_contours != 0u) {
			float t = floor(h / TIER);
			if (floor(height_at(g + ivec2(1, 0)) / TIER) != t || floor(height_at(g + ivec2(0, 1)) / TIER) != t) {
				col *= 0.82;
			}
		}
	}
	// Fog: visible terrain is shown live and remembered; explored terrain shows dim as it was
	// last seen; unexplored terrain is black, or (map known) dim as it is now.
	float tag = TAG_TERRAIN;
	bool black = false; // Never seen and not to be known: nothing may be drawn on it.
	if ((imageLoad(vis, g).r & 1u) != 0u) {
		imageStore(memory, g, vec4(col, 1.0));
		if (deco_glow || (m == M_LAVA && lava_flow(vec2(g)) >= LAVA_CRUST)) {
			tag = TAG_GLOW; // The lighting pass leaves it bright, even at night.
		}
		// Ore glints.
		float spark = sparkle_near(g) * SPARKLE_STRENGTH;
		if (spark > 0.03) {
			col = mix(col, SPARKLE_COLOR, spark);
			if (spark > 0.3) {
				tag = TAG_GLOW; // The lighting pass leaves it bright, even at night.
			}
		}
	} else {
		vec4 seen = imageLoad(memory, g);
		if (seen.a == 0.0 && p.hide_unexplored == 0u) {
			seen = vec4(col, 1.0);
		}
		black = seen.a == 0.0;
		float grey = dot(seen.rgb, vec3(0.3, 0.5, 0.2));
		col = seen.a > 0.0 ? mix(seen.rgb, vec3(grey), 0.5) * 0.55 : vec3(0.0);
		// Faint glints out of sight, on ground the player knows.
		if (seen.a > 0.0) {
			col = mix(col, SPARKLE_COLOR, sparkle_near(g) * SPARKLE_UNSEEN);
		}
	}
	if (p.collect_radius > 0.0) {
		float d = distance(vec2(g) + 0.5, vec2(p.size) * 0.5);
		if (abs(d - p.collect_radius) < 0.5) {
			col = mix(col, vec3(0.45, 0.85, 1.0), 0.35);
		}
	}
	if (p.preview_mode != 0u && !black) { // Its edge follows the heights: hidden on black ground.
		col = preview_tint(col, g);
	}
	if (p.show_flow != 0u) {
		float d = imageLoad(dist, g / int(p.cell_px)).r;
		if (d >= INF_DIST * 0.5) {
			col = mix(col, vec3(1.0, 0.0, 0.0), 0.35);
		} else {
			col = mix(col, vec3(fract(d / 40.0)), 0.35);
		}
	}
	imageStore(color_out, g, vec4(col, tag));
}
