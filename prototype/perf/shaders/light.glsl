#[compute]
#version 450
// Lighting: lights the finished picture (terrain, enemies, buildings) with the sun or the moon.
// Every pixel gets a surface height: the ground's height plus raised rock, walls, buildings,
// enemies and a little bump from each cell's shade byte. Normals come from that height field
// (a Sobel filter), shadows from a short march toward the light, and ambient occlusion from
// taller surfaces close by. The land itself reads in depth: its slope is also measured a few px
// wide and exaggerated, valleys get less sky light, and hills cast long shadows (a coarse march
// over the ground); cliffs show as terraces (a face painted below each shelf that drops down the
// screen, lit rims on shelf edges). The color image's alpha says what drew each pixel (TAG_* in
// common.glslinc). Writes a separate image, so neighbors can be read while others are written.
// With lighting off it only copies the picture (alpha back to 1).
#include "common.glslinc"

layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0, r32ui) uniform restrict readonly uimage2D world;
layout(set = 0, binding = 1, rg32f) uniform restrict readonly image2D height;
layout(set = 0, binding = 2, rgba8) uniform restrict readonly image2D color_in;
layout(set = 0, binding = 3, rgba8) uniform restrict writeonly image2D lit_out;
// Light from fire, acid, blasts and beams at a quarter resolution (light_map.glsl).
layout(set = 0, binding = 4, rgba16f) uniform restrict readonly image2D light_map;

layout(push_constant, std430) uniform Params {
	ivec2 size;
	uint frame;
	uint enabled;
	vec4 light_dir; // xyz: toward the sun or moon (x east, y south, z up); w: terrain shading (slope gain).
	vec4 light_color; // rgb, w = strength.
	vec4 ambient; // rgb: sky light that reaches everything not occluded; w: valley shade (0 = none).
	vec4 tune; // x terrain relief (levels to px), y rock height, z shadow strength, w occlusion strength.
	vec4 glow; // Buildings' own light: rgb, w = strength (0 by day).
	vec4 fire; // x: strength of the light map (fire and blasts; stronger at night), y: its cell size in px,
	// z: real seconds (cloud drift), w: cloud shadow strength (0 = none).
	vec4 core_glow; // rgb: the core's light at night, a pale shade of the player's core color;
	// w: how far hills cast their shadows, in px (0 = only the short near shadows).
} p;

// Heights in world pixels above the ground.
const float WALL_H = 2.5;
const float TRUNK_H = 2.0; // Tree trunks (phase 3).
const float BUILDING_H = 1.5;
const float UNIT_H = 1.0;
const float FLYER_H = 6.0;
// Tree crowns (canopy.glsl): above the trunks, rounder toward the middle (the dome in the tag).
const float CANOPY_H = 4.0;
const float CANOPY_DOME = 2.5;
// Cloud shadows (phase 4): broad soft patches of the sun's light taken away, drifting.
const float CLOUD_SCALE = 180.0;
const vec2 CLOUD_DRIFT = vec2(6.0, 2.5); // px per second.
const int SHADOW_STEPS = 12;
// Terrain depth (user, 2026-12-23): the land's slope is also measured SLOPE_SPAN px each way, so
// gentle hills spread over many pixels still tilt the light (times the slope gain, p.light_dir.w).
const int SLOPE_SPAN = 3;
const float SLOPE_CAP = 0.8; // The steepest the exaggerated slope gets (rise per px, ~40°).
// Valleys: ground lower than the land VALLEY_RADIUS px around gets less sky light, fully so
// VALLEY_LEVELS levels below it.
const float VALLEY_RADIUS = 12.0;
const float VALLEY_LEVELS = 4.0;
// Hill shadows: a coarse march over the ground alone, HILL_STEP px a step, out to p.core_glow.w px.
const float HILL_STEP = 3.0;
const int HILL_STEPS_MAX = 24;
// Terraces (user, 2026-12-23): where the land drops toward the bottom of the screen at least
// 1/FACE_PX levels a pixel (about a cliff, CLIFF_STEP), the upper shelf's face is painted onto the
// lower ground below the edge, FACE_PX px per level of drop, at most FACE_MAX px. Nothing moves:
// it only covers a few px of ground in the picture. Shelf edges get a lit rim (RIM_LIGHT), and
// edges dropping any other way a dark line at their foot (FOOT_DARK).
const float FACE_PX = 0.75;
const int FACE_MAX = 12;
const float RIM_LIGHT = 1.35;
const float FOOT_DARK = 0.7;
// A face's color leans toward bare stone, and it is lit "wrapped" (half the sun even facing away,
// as from light bounced off the ground below), so a wall in shade still reads as a wall.
const vec3 FACE_STONE = vec3(0.56, 0.49, 0.41);
const float FACE_SUN = 0.7;
// The least light an enemy or building gets, so they stay readable at night and in shadow.
const float UNIT_FLOOR = 0.6;
const float BUILDING_FLOOR = 0.5;
// Building glow: the light map's alpha is the blurred share of building pixels around a pixel;
// GLOW_GAIN turns it into light (a lone building ~0.6 next to it, a packed block saturates).
const float GLOW_GAIN = 18.0;
// The brightest building glow can make a pixel (its brightest channel), up to a sunlit noon
// (~1.1): uncapped, a packed base at night was brighter than day; 0.8 gave no real
// illumination (user, 2026-12-22). Fire, blasts and beams aren't capped.
const float GLOW_CEILING = 1.1;
// The core lights the hollow around it at night (it stands in the middle of the map) in its own
// color (p.core_glow).
const float CORE_GLOW_RADIUS = 50.0;

// The light map at [param g], blended between its four nearest cells: rgb fire and blast light,
// a the share of building pixels nearby.
vec4 light_map_at(ivec2 g) {
	ivec2 map_size = imageSize(light_map);
	vec2 at = (vec2(g) + 0.5) / p.fire.y - 0.5;
	ivec2 base = ivec2(floor(at));
	vec2 f = at - vec2(base);
	vec4 a = imageLoad(light_map, clamp(base, ivec2(0), map_size - 1));
	vec4 b = imageLoad(light_map, clamp(base + ivec2(1, 0), ivec2(0), map_size - 1));
	vec4 c = imageLoad(light_map, clamp(base + ivec2(0, 1), ivec2(0), map_size - 1));
	vec4 d = imageLoad(light_map, clamp(base + ivec2(1, 1), ivec2(0), map_size - 1));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

bool is_glow_material(uint m) {
	return m == M_FIRE || m == M_ACID || m == M_BLAST || m == M_CORE || m == M_LAVA;
}

// The surface height at [param q]. Enemies and debris count only when [param with_units] (for
// shadows); normals ignore them, so the ground around an enemy doesn't tilt.
float surface_at(ivec2 q, bool with_units) {
	q = clamp(q, ivec2(0), p.size - 1);
	float h = imageLoad(height, q).r * p.tune.x;
	float tag = imageLoad(color_in, q).a;
	if (tag < 0.4) {
		return h; // Glowing effects are flat.
	}
	if (tag < 0.62) {
		return h + BUILDING_H;
	}
	if (tag < 0.92 && with_units) {
		return h + (tag > 0.8 ? FLYER_H : UNIT_H);
	}
	if (tag > 0.92 && tag < 0.99) {
		return h + CANOPY_H + clamp((tag - TAG_CANOPY) / TAG_CANOPY_SPAN, 0.0, 1.0) * CANOPY_DOME;
	}
	uint c = imageLoad(world, q).r;
	uint m = mat_of(c);
	float bump = float(shade_of(c)) / 255.0;
	if (m == M_STONE || m == M_ORE) {
		// Chunky: half the bump comes from the 2x2 block the pixel is in.
		float block = float(shade_of(imageLoad(world, q & ~1).r)) / 255.0;
		// Ore stands out most; dirt is smoother, hard rock rougher than stone.
		uint hard = hardness_of(c);
		float relief = m == M_ORE ? 1.2 : (hard == HARD_DIRT ? 0.5 : (hard == HARD_ROCK ? 1.1 : 0.9));
		return h + p.tune.y + (bump * 0.4 + block * 0.6) * relief;
	}
	if (m == M_WALL) {
		return h + WALL_H + bump * 0.2;
	}
	if (m == M_BEDROCK) {
		return h + p.tune.y + 0.5 + bump * 0.5; // A touch above rock, rough.
	}
	if (is_debris(m)) {
		// Bigger piles stand taller.
		return h + 0.2 + log2(float(pile_of(c))) * 0.2 + bump * 0.4;
	}
	if (m == M_GRASS) {
		return h + bump * 0.35;
	}
	if (m == M_WOOD) {
		return h + TRUNK_H + bump * 0.3; // Trunks stand tall and cast shadows.
	}
	if (m == M_BRUSH) {
		return h + 0.3 + bump * 0.5;
	}
	if (m == M_SNOW) {
		return h + 0.15 + bump * 0.15;
	}
	if (m == M_EMPTY) {
		return h + bump * 0.2;
	}
	return h; // Liquids, gases, fire: flat.
}

// The ground's height at [param q] in levels (no rock, buildings or units on it).
float ground_at(ivec2 q) {
	return imageLoad(height, clamp(q, ivec2(0), p.size - 1)).r;
}

// How far down the painted cliff face [param g] lies: 0 just under the shelf's edge, 1 at its
// foot, -1 when no face covers it (see FACE_PX).
float face_depth(ivec2 g) {
	float h = ground_at(g);
	float best_len = 0.0;
	int best_k = 0;
	for (int k = 1; k <= FACE_MAX; k++) {
		float len = (ground_at(g - ivec2(0, k)) - h) * FACE_PX;
		if (len >= float(k) && len > best_len) {
			best_len = len;
			best_k = k;
		}
	}
	return best_k == 0 ? -1.0 : clamp((float(best_k) - 0.5) / best_len, 0.0, 1.0);
}

// The share of the sun's light that gets through the clouds at [param g].
float cloud_light(ivec2 g) {
	if (p.fire.w <= 0.0) {
		return 1.0;
	}
	vec2 at = vec2(g) - CLOUD_DRIFT * p.fire.z;
	float n = value_noise(at, CLOUD_SCALE) * 0.65 + value_noise(at + 517.0, CLOUD_SCALE * 0.4) * 0.35;
	return 1.0 - p.fire.w * smoothstep(0.5, 0.72, n);
}

void main() {
	ivec2 g = ivec2(gl_GlobalInvocationID.xy);
	if (g.x >= p.size.x || g.y >= p.size.y) {
		return;
	}
	vec4 src = imageLoad(color_in, g);
	vec3 col = src.rgb;
	float tag = src.a;
	if (p.enabled == 0u || dot(col, col) < 1e-6) {
		imageStore(lit_out, g, vec4(col, 1.0)); // Lighting off, or unexplored black.
		return;
	}
	uint m = mat_of(imageLoad(world, g).r);
	bool terrain = tag >= 0.99; // Crowns (0.93-0.98) are lit like terrain but aren't the ground.
	bool building = tag > 0.4 && tag < 0.62;
	bool unit = tag > 0.62 && tag < 0.92;
	if (tag < 0.4 || (terrain && is_glow_material(m))) {
		imageStore(lit_out, g, vec4(col, 1.0)); // Glows: fire, acid, blasts, the core, beams.
		return;
	}

	// Terraces: the painted cliff face below a shelf, lit rims on shelf edges, dark lines at the
	// foot of edges that drop sideways or up the screen.
	// Terrain depth is on while the slope gain is above 0 (GpuWorld.terrain_depth).
	bool depth = terrain && p.light_dir.w > 0.0;
	float face = depth && !is_gas(m) ? face_depth(g) : -1.0;
	float edge = 1.0;
	if (depth && face < 0.0) {
		float h0 = ground_at(g);
		float cliff = 1.0 / FACE_PX;
		bool rim = false;
		bool foot = false;
		const ivec2 SIDES[4] = ivec2[4](ivec2(1, 0), ivec2(-1, 0), ivec2(0, 1), ivec2(0, -1));
		for (int k = 0; k < 4; k++) {
			float diff = h0 - ground_at(g + SIDES[k]);
			rim = rim || diff >= cliff;
			// A shelf above (k 3) casts a face here instead.
			foot = foot || (k != 3 && -diff >= cliff);
		}
		edge = rim ? RIM_LIGHT : (foot ? FOOT_DARK : 1.0);
	}
	if (face >= 0.0) {
		// Strata: rows alternate, with a little grain every 2 px.
		float band = (g.y & 1) == 0 ? 0.88 : 1.0;
		col = mix(col, FACE_STONE, 0.4) * band * (0.92 + 0.1 * rand01(hash3(uint(g.x >> 1), uint(g.y), 13u)));
	}

	// Normal from the height field (Sobel); enemies are lit as flat tops.
	float base = surface_at(g, true);
	vec3 n = vec3(0.0, 0.0, 1.0);
	if (!unit) {
		float s[9];
		for (int y = 0; y < 3; y++) {
			for (int x = 0; x < 3; x++) {
				s[y * 3 + x] = surface_at(g + ivec2(x - 1, y - 1), false);
			}
		}
		float gx = ((s[2] + 2.0 * s[5] + s[8]) - (s[0] + 2.0 * s[3] + s[6])) / 8.0;
		float gy = ((s[6] + 2.0 * s[7] + s[8]) - (s[0] + 2.0 * s[1] + s[2])) / 8.0;
		if (depth && !is_liquid(m)) {
			// The land's own slope, measured wide and exaggerated: hills read round, ramps tilt.
			ivec2 dx = ivec2(SLOPE_SPAN, 0);
			ivec2 dy = ivec2(0, SLOPE_SPAN);
			vec2 wide = vec2(ground_at(g + dx) - ground_at(g - dx), ground_at(g + dy) - ground_at(g - dy))
				/ float(2 * SLOPE_SPAN) * p.light_dir.w;
			// Cap: gentle slopes get the whole gain, steep ones stop at SLOPE_CAP (else a steep
			// bank facing away from the noon sun tips past it and turns black).
			wide *= min(1.0, SLOPE_CAP / max(length(wide), 1e-4));
			gx += wide.x;
			gy += wide.y;
		}
		n = normalize(vec3(-gx, -gy, 1.0));
	}
	if (face >= 0.0) {
		// A face looks down the screen (south): rounded over at the top, upright lower down.
		n = normalize(vec3(0.0, 1.0, mix(0.8, 0.15, face)));
	}
	if (terrain && is_liquid(m) && face < 0.0) {
		// Slow ripples on liquids.
		float t = float(p.frame) * 0.05;
		vec2 q = vec2(g);
		n = normalize(n + vec3(sin(q.y * 0.9 + t) * 0.12, sin(q.x * 0.7 - t * 1.3) * 0.12, 0.0));
	}

	vec3 l = normalize(p.light_dir.xyz);
	float diffuse = face >= 0.0 ? clamp(dot(n, l) * 0.5 + 0.5, 0.0, 1.0) * FACE_SUN : max(dot(n, l), 0.0);

	// Shadow: march toward the light; anything taller than the ray blocks it.
	float shadow = 0.0;
	float flat_len = length(l.xy);
	if (l.z > 0.0 && diffuse > 0.0 && flat_len > 1e-3 && face < 0.0) {
		vec2 dir = l.xy / flat_len;
		float rise = l.z / flat_len;
		vec2 start = vec2(g) + 0.5;
		for (int i = 1; i <= SHADOW_STEPS; i++) {
			float ray = base + rise * float(i) + 0.15;
			float over = surface_at(ivec2(start + dir * float(i)), true) - ray;
			shadow = max(shadow, clamp(over * 0.8, 0.0, 1.0));
			if (shadow >= 1.0) {
				break;
			}
		}
		// Hill shadows: the same test farther out, coarser, over the ground alone. The start is
		// jittered per pixel (fixed, so it doesn't flicker) so the steps don't show as bands.
		int hill_steps = min(int(p.core_glow.w / HILL_STEP), HILL_STEPS_MAX);
		float jitter = rand01(hash3(uint(g.x), uint(g.y), 71u)) * HILL_STEP;
		for (int i = 1; i <= HILL_STEPS_MAX && shadow < 1.0; i++) {
			if (i > hill_steps) {
				break;
			}
			float dist = float(i) * HILL_STEP + jitter;
			float ray = base + rise * dist + 0.3;
			float over = ground_at(ivec2(start + dir * dist)) * p.tune.x - ray;
			shadow = max(shadow, clamp(over * 0.5, 0.0, 1.0));
		}
	}

	// Valleys: ground below the land around it gets less sky light (and a little less sun).
	float valley = 1.0;
	if (terrain && p.ambient.w > 0.0) {
		float around = 0.0;
		for (int k = 0; k < 8; k++) {
			float ang = float(k) * 0.785398;
			around += ground_at(g + ivec2(round(vec2(cos(ang), sin(ang)) * VALLEY_RADIUS)));
		}
		float deep = around / 8.0 - ground_at(g);
		valley = 1.0 - p.ambient.w * smoothstep(0.0, VALLEY_LEVELS, deep);
	}

	// Ambient occlusion: taller surfaces 2 or 4 px away (alternating by direction) block some sky light.
	float ao = 1.0;
	if (!unit) {
		float occ = 0.0;
		for (int k = 0; k < 8; k++) {
			float ang = float(k) * 0.785398;
			vec2 d = vec2(cos(ang), sin(ang));
			// Alternate 2 and 4 px out: half the reads of sampling both.
			float r = (k % 2 == 0) ? 2.0 : 4.0;
			occ += clamp((surface_at(g + ivec2(round(d * r)), false) - base) / r, 0.0, 1.0) * (k % 2 == 0 ? 1.0 : 0.6);
		}
		ao = 1.0 - clamp(occ / 6.4, 0.0, 1.0) * p.tune.w;
	}
	if (face >= 0.0) {
		ao = 1.0 - 0.3 * face; // Darker toward the foot.
	}

	float lit_share = diffuse * (1.0 - shadow * p.tune.z) * cloud_light(g);
	vec3 light = p.ambient.rgb * ao * valley + p.light_color.rgb * p.light_color.w * lit_share * (0.5 + 0.5 * valley);
	light *= edge;
	if (unit) {
		light = max(light, vec3(UNIT_FLOOR));
	} else if (building) {
		light = max(light, vec3(BUILDING_FLOOR));
	} else if (terrain && (m == M_ORE_BITS || m == M_ESSENCE)) {
		light = mix(light, vec3(0.85), 0.5); // Loose ore and essence stay readable under colored night light.
	}
	vec4 map = light_map_at(g);
	// Buildings glow at night: their bodies light up and pool light on the ground around them.
	if (p.glow.w > 0.01) {
		float near = building ? 1.0 : 1.0 - exp(-map.a * GLOW_GAIN);
		vec3 glow = p.glow.rgb * p.glow.w * near * (building ? 0.8 : ao);
		float core_d = distance(vec2(g) + 0.5, vec2(p.size) * 0.5);
		glow += p.core_glow.rgb * p.glow.w * 0.6 * (1.0 - smoothstep(4.0, CORE_GLOW_RADIUS, core_d)) * ao;
		// Glow tops the light up to GLOW_CEILING at most, scaled whole so it keeps its color.
		float room = max(GLOW_CEILING - max(light.r, max(light.g, light.b)), 0.0);
		float peak = max(glow.r, max(glow.g, glow.b));
		light += peak > room ? glow * (room / peak) : glow;
	}
	// Fire, acid, blasts and beams light their surroundings.
	if (p.fire.x > 0.0) {
		light += map.rgb * p.fire.x * (unit ? 1.0 : ao);
	}
	vec3 out_col = col * light;

	// Shine: ore glints, water glares, buildings catch the light.
	float shine = 0.0;
	if (building) {
		shine = 0.3;
	} else if (terrain && m == M_ORE) {
		shine = 0.6;
	} else if (terrain && (m == M_WATER || m == M_ICE)) {
		shine = m == M_ICE ? 0.8 : 0.7;
	} else if (terrain && m == M_MUD) {
		shine = 0.3;
	} else if (terrain && m == M_WALL) {
		shine = 0.25;
	}
	if (shine > 0.0) {
		vec3 half_vec = normalize(l + vec3(0.0, 0.0, 1.0));
		float spec = pow(max(dot(n, half_vec), 0.0), 24.0) * shine * lit_share * p.light_color.w;
		out_col += p.light_color.rgb * spec;
	}
	imageStore(lit_out, g, vec4(out_col, 1.0));
}
