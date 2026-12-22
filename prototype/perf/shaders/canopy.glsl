#[compute]
#version 450
// Tree crowns over the world (surface world phase 4; DESIGN.md "Phase 4 decisions"): looks
// only, never in the way. Three modes:
// - BUILD (new map, saved map, paint): each pixel finds the trunk pixel (M_WOOD) whose crown
//   covers it and stores the offset to it, the crown's dome (1 over the trunk, 0 at the edge) and
//   a tone per crown in the canopy image (r32ui; 0 = no crown).
// - REVEAL (each tick): a coarse grid (REVEAL_CELL px) marks cells where the color image holds an
//   enemy or a building, so crowns can turn see-through round them cheaply.
// - DRAW (each tick, after enemies, turrets and bullets, before the lighting): draws the crowns.
//   A crown shows only while its trunk pixel is still wood (chars while it burns, gone once
//   felled or burnt) and turns see-through near enemies, buildings and the cursor, and thin
//   everywhere while the player places a building.
#include "common.glslinc"
#include "biome.glslinc"

layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0, r32ui) uniform restrict readonly uimage2D world;
layout(set = 0, binding = 1, rgba8) uniform restrict image2D color;
layout(set = 0, binding = 2, r32ui) uniform restrict uimage2D canopy;
layout(set = 0, binding = 3, r8ui) uniform restrict uimage2D reveal;
// Fog of war, as in world_render.glsl: bit 0 of vis = visible now; memory's alpha = explored.
layout(set = 0, binding = 4, r32ui) uniform restrict readonly uimage2D vis;
layout(set = 0, binding = 5, rgba8) uniform restrict readonly image2D memory;
layout(set = 0, binding = 6, r8ui) uniform restrict readonly uimage2D biome_ids;
layout(set = 0, binding = 7, std430) restrict readonly buffer Biomes {
	Biome biomes[];
};

layout(push_constant, std430) uniform Params {
	ivec2 size;
	uint mode;
	uint frame;
	vec2 cursor; // World px; crowns clear round it.
	float cursor_radius; // 0 = no cursor reveal.
	uint thin; // 1 = the player is placing a building: every crown see-through.
	uint hide_unexplored;
	float time;
	uint lit; // 1 = the lighting pass shades the crowns, so bake in less shading here.
	uint pad0;
} p;

const uint MODE_BUILD = 0u;
const uint MODE_REVEAL = 1u;
const uint MODE_DRAW = 2u;

// Crowns: radius per trunk between CROWN_MIN and CROWN_MIN + CROWN_SPREAD px (searched up to
// CROWN_SEARCH), a leafy, ragged edge.
const float CROWN_MIN = 4.0;
const float CROWN_SPREAD = 2.5;
const int CROWN_SEARCH = 7;
const float CROWN_RAGGED = 0.3;
// Reveal: the grid's cell size, then fully clear within REVEAL_NEAR px of an enemy or building
// cell's middle, back to full crown at REVEAL_FAR.
const int REVEAL_CELL = 4;
const float REVEAL_NEAR = 5.0;
const float REVEAL_FAR = 10.0;
// What's left of a crown at its clearest (a faint trace keeps its shape readable), and while
// the player places a building.
const float REVEAL_LEFT = 0.2;
const float THIN_LEFT = 0.35;
const vec3 CHAR = vec3(0.10, 0.07, 0.05);
const vec3 EMBER = vec3(1.0, 0.45, 0.1);
const vec3 SNOW_CAP = vec3(0.82, 0.87, 0.92);

// The crown radius of the trunk pixel at [param q]: one per 5 px cell, so a trunk's pixels mostly
// share it (a trunk across two cells gets a lumpy crown, which reads as foliage).
float crown_radius(ivec2 q) {
	uvec2 cell = uvec2((q + 4096) / 5);
	return CROWN_MIN + CROWN_SPREAD * rand01(hash3(cell.x, cell.y, 7700u));
}

uint crown_tone(ivec2 q) {
	uvec2 cell = uvec2((q + 4096) / 5);
	return hash3(cell.x, cell.y, 7701u) & 0xFFu;
}

// Canopy cell: bit 0 set, bits 1-4 dx + 7, bits 5-8 dy + 7 (to the trunk pixel), 9-16 dome, 17-24 tone.
uint make_crown(ivec2 offset, float dome, uint tone) {
	uvec2 o = uvec2(offset + 7);
	return 1u | (o.x << 1) | (o.y << 5) | (uint(clamp(dome, 0.0, 1.0) * 255.0) << 9) | (tone << 17);
}
ivec2 crown_offset(uint c) { return ivec2(int((c >> 1) & 15u), int((c >> 5) & 15u)) - 7; }
float crown_dome(uint c) { return float((c >> 9) & 0xFFu) / 255.0; }
float crown_tone_of(uint c) { return float((c >> 17) & 0xFFu) / 255.0; }

void build(ivec2 g) {
	float best = 1.0;
	ivec2 best_offset = ivec2(0);
	ivec2 best_trunk = ivec2(-1);
	float ragged = (value_noise(vec2(g), 2.0) - 0.5) * CROWN_RAGGED;
	for (int dy = -CROWN_SEARCH; dy <= CROWN_SEARCH; dy++) {
		for (int dx = -CROWN_SEARCH; dx <= CROWN_SEARCH; dx++) {
			ivec2 q = g + ivec2(dx, dy);
			if (any(lessThan(q, ivec2(0))) || any(greaterThanEqual(q, p.size))) {
				continue;
			}
			if (mat_of(imageLoad(world, q).r) != M_WOOD) {
				continue;
			}
			float d = length(vec2(dx, dy)) / crown_radius(q) + ragged;
			if (d < best) {
				best = d;
				best_offset = ivec2(dx, dy);
				best_trunk = q;
			}
		}
	}
	uint c = 0u;
	if (best_trunk.x >= 0) {
		c = make_crown(best_offset, 1.0 - best * best, crown_tone(best_trunk));
	}
	imageStore(canopy, g, uvec4(c));
}

void mark_reveal(ivec2 cell) {
	uint found = 0u;
	for (int y = 0; y < REVEAL_CELL && found == 0u; y++) {
		for (int x = 0; x < REVEAL_CELL; x++) {
			ivec2 q = cell * REVEAL_CELL + ivec2(x, y);
			if (q.x >= p.size.x || q.y >= p.size.y) {
				continue;
			}
			float tag = imageLoad(color, q).a;
			// Buildings, ground enemies, flyers and debris (TAG_BUILDING .. TAG_FLYER).
			if (tag > 0.4 && tag < 0.92) {
				found = 1u;
				break;
			}
		}
	}
	imageStore(reveal, cell, uvec4(found));
}

// How see-through the crown is at [param g]: 0 = whole, 1 = cleared.
float reveal_at(ivec2 g) {
	vec2 at = vec2(g) + 0.5;
	ivec2 cell = g / REVEAL_CELL;
	ivec2 cells = imageSize(reveal);
	float r = 0.0;
	for (int dy = -2; dy <= 2; dy++) {
		for (int dx = -2; dx <= 2; dx++) {
			ivec2 c = cell + ivec2(dx, dy);
			if (any(lessThan(c, ivec2(0))) || any(greaterThanEqual(c, cells))) {
				continue;
			}
			if (imageLoad(reveal, c).r != 0u) {
				vec2 middle = (vec2(c) + 0.5) * float(REVEAL_CELL);
				r = max(r, 1.0 - smoothstep(REVEAL_NEAR, REVEAL_FAR, distance(at, middle)));
			}
		}
	}
	if (p.cursor_radius > 0.0) {
		r = max(r, 1.0 - smoothstep(p.cursor_radius * 0.6, p.cursor_radius, distance(at, p.cursor)));
	}
	return r;
}

void draw(ivec2 g) {
	uint c = imageLoad(canopy, g).r;
	if (c == 0u) {
		return;
	}
	ivec2 offset = crown_offset(c);
	ivec2 trunk = clamp(g + offset, ivec2(0), p.size - 1);
	uint trunk_m = mat_of(imageLoad(world, trunk).r);
	if (trunk_m != M_WOOD && trunk_m != M_FIRE) {
		return; // Felled or burnt.
	}
	bool burning = trunk_m == M_FIRE;
	vec4 under = imageLoad(color, g);
	float dome = crown_dome(c);
	uint biome = imageLoad(biome_ids, g).r;
	if (biome >= uint(biomes.length())) {
		biome = BIOME_MEADOW; // Classic maps: painted trunks get broadleaf crowns.
	}

	// Leaves: the biome's color, a tone per crown, clumps, darker toward the edge, and a lit side
	// toward the top left (half of it when the lighting pass adds its own).
	vec3 leaf = biomes[biome].canopy.rgb;
	float tone = crown_tone_of(c);
	leaf *= 0.9 + 0.2 * tone;
	leaf = mix(leaf, leaf * vec3(1.15, 1.05, 0.8), step(0.8, tone)); // A few yellower crowns.
	float clumps = value_noise(vec2(g), 2.0);
	float fine = rand01(hash3(uint(g.x), uint(g.y), 7702u));
	leaf *= 0.82 + 0.3 * clumps + 0.08 * fine;
	float bake = p.lit != 0u ? 0.5 : 1.0;
	vec2 from_trunk = -vec2(offset);
	float lit_side = length(from_trunk) > 0.0 ? dot(normalize(from_trunk), vec2(-0.7071, -0.7071)) * (1.0 - dome) : 0.0;
	leaf *= 1.0 + bake * (0.3 * (dome - 0.5) + 0.3 * lit_side);
	if (dome < 0.12) {
		leaf *= 0.75; // A dark rim sets crowns apart.
	}
	if (biome == BIOME_TUNDRA && clumps > 0.55 && dome > 0.25 && lit_side > -0.2) {
		leaf = mix(leaf, SNOW_CAP, 0.7); // Snow on the boughs.
	}

	float tag = TAG_CANOPY + dome * TAG_CANOPY_SPAN;
	if (burning) {
		// Leaves burn away: some pixels gone, the rest charred with flickering embers.
		uint flicker = hash3(uint(g.x), uint(g.y), p.frame / 4u);
		float roll = rand01(flicker);
		if (roll < 0.35) {
			return;
		}
		if (roll > 0.85) {
			leaf = EMBER;
			tag = TAG_GLOW;
		} else {
			leaf = mix(CHAR, leaf, 0.25);
		}
	}

	float opacity = 1.0 - (1.0 - REVEAL_LEFT) * reveal_at(g);
	if (p.thin != 0u) {
		opacity = min(opacity, THIN_LEFT);
	}
	// Fog: out of sight, crowns dim like the ground under them (as world_render.glsl does).
	if ((imageLoad(vis, g).r & 1u) == 0u) {
		vec4 seen = imageLoad(memory, g);
		if (seen.a == 0.0 && p.hide_unexplored != 0u) {
			return; // Never seen: stays black.
		}
		float grey = dot(leaf, vec3(0.3, 0.5, 0.2));
		leaf = mix(leaf, vec3(grey), 0.5) * 0.55;
		tag = TAG_CANOPY + dome * TAG_CANOPY_SPAN;
	}
	vec3 col = mix(under.rgb, clamp(leaf, 0.0, 1.0), opacity);
	imageStore(color, g, vec4(col, opacity >= 0.5 ? tag : under.a));
}

void main() {
	ivec2 g = ivec2(gl_GlobalInvocationID.xy);
	if (p.mode == MODE_REVEAL) {
		if (g.x >= imageSize(reveal).x || g.y >= imageSize(reveal).y) {
			return;
		}
		mark_reveal(g);
		return;
	}
	if (g.x >= p.size.x || g.y >= p.size.y) {
		return;
	}
	if (p.mode == MODE_BUILD) {
		build(g);
	} else {
		draw(g);
	}
}
