#[compute]
#version 450
// One material-sim pass over 2x2 blocks (Margolus neighborhood). Each thread owns one
// block, so it can update in place without races. Alternating the block offset between
// passes lets fire, explosions, gas and liquid spread across block borders.
// Mobile materials settle by density: the denser of two neighbors takes the lower ground,
// so liquids run downhill and rest in basins. Explosions dig the ground down (to a limit).
#include "common.glslinc"
#include "deco.glslinc"

layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0, r32ui) uniform restrict uimage2D world;
layout(set = 0, binding = 1, rg32f) uniform restrict image2D height;
// Per-tick counters (see agents.glsl); this pass counts the pile units acid dissolves.
layout(set = 0, binding = 2, std430) restrict buffer Stats {
	uint stats[];
};
// Floor decoration (deco.glslinc): fire and blasts leave scorch marks, which fade.
layout(set = 0, binding = 3, r8ui) uniform restrict uimage2D deco;

layout(push_constant, std430) uniform Params {
	ivec2 size;
	ivec2 offset;
	uint frame;
	float dig_rate; // Levels an explosion digs per pass.
	uint pad1;
	uint pad2;
} p;

// Height differences smaller than this count as flat.
const float FLAT = 0.05;
// Rubble only slides down slopes steeper than this (its angle of repose).
const float REPOSE = 1.0;

// Acid: chance per pass its life drops by one (255 life ≈ 8.5 s at 2 passes a tick), chance
// per pass it eats a stone or wall cell in its block, and the life that costs it.
const float ACID_DECAY = 0.25;
const float ACID_EAT = 0.004;
// Chance per pass it bites a rubble or ore-bits pile in its block (ACID_PILE_BITE units each).
const float ACID_EAT_PILE = 0.04;
// Sprayed water (life > 0; map water has life 0 and stays): chance per pass its life drops by
// one; the Sprayer's 30 life dries in about 3 s (user, 2026-12-21: no flooded map).
const float WATER_DECAY = 0.08;

// Steepest wall a crater may have, per pixel (diagonals included). Below CLIFF_STEP, so
// digging never makes a cliff.
const float CRATER_SLOPE = 1.0;

// Scorch marks: chance per pass a block's marks fade one step (the variant, 7 = fresh). At 120
// passes a second a fresh mark is gone in about two minutes.
const float SCORCH_FADE = 0.0005;

// Surface materials (phase 3): chance per pass that fire (or lava) in the block catches each.
const float BRUSH_CATCH = 0.45; // Dry brush flares up...
const uint BRUSH_FIRE = 14u; // ...and burns out fast.
const float WOOD_CATCH = 0.03; // Trunks are slow to catch...
const uint WOOD_FIRE = 220u; // ...then burn long (over LONG_FIRE: at half speed).
const float SNOW_MELT = 0.15; // Snow melts into a puddle that dries (sprayed water's life)...
const uint SNOW_PUDDLE = 30u;
const float ICE_MELT = 0.05; // ...ice into lake water, which stays.
// Lava and water in one block: chance per pass the water boils off (smoke) and the lava cools
// into hard rock.
const float LAVA_QUENCH = 0.2;

// Neighbors may be lowered by other threads in this pass; heights only go down, so a
// stale read is the higher value and only makes the crater shallower.
float highest_neighbor(ivec2 q) {
	float top = -1.0e9;
	for (int dy = -1; dy <= 1; dy++) {
		for (int dx = -1; dx <= 1; dx++) {
			if (dx != 0 || dy != 0) {
				ivec2 n = clamp(q + ivec2(dx, dy), ivec2(0), p.size - 1);
				top = max(top, imageLoad(height, n).r);
			}
		}
	}
	return top;
}

bool can_swap(uint m) { return m == M_EMPTY || is_mobile(m); }

// Chance per pass that a block pair settles: the heavier cell moves to the lower ground.
float settle_chance(uint heavy, uint light, float drop) {
	uint m = is_mobile(heavy) ? heavy : light; // The one that actually moves.
	if (is_liquid(m)) return 0.9;
	if (is_debris(m)) return drop > REPOSE ? 0.5 : 0.0;
	if (m == M_SMOKE) return 0.4;
	return 0.25; // Heavy gases creep.
}

// Chance per pass that a gas drifts sideways on flat ground (liquids and rubble rest).
float drift_chance(uint a, uint b) {
	if (is_liquid(a) || is_liquid(b) || is_debris(a) || is_debris(b)) return 0.0;
	if (a == M_SMOKE || b == M_SMOKE) return 0.3;
	if (is_gas(a) || is_gas(b)) return 0.06;
	return 0.0;
}

// Blasts of a Charge's shell of Frost, Lightning, Acid or Poison light nothing: they leave a puff
// of smoke in the element's color, for about this many ticks (user, 2026-12-29).
const uint COLD_SMOKE = 20u;
bool is_cold_blast(uint kind) { return kind > EL_FIRE && kind < BLAST_SPARING; }

void main() {
	ivec2 o = ivec2(gl_GlobalInvocationID.xy) * 2 + p.offset;
	if (o.x + 1 >= p.size.x || o.y + 1 >= p.size.y) {
		return;
	}
	ivec2 pos[4] = ivec2[4](o, o + ivec2(1, 0), o + ivec2(0, 1), o + ivec2(1, 1));
	uint c[4];
	vec2 hg[4]; // x = height, y = dig floor.
	for (int i = 0; i < 4; i++) {
		c[i] = imageLoad(world, pos[i]).r;
		hg[i] = imageLoad(height, pos[i]).rg;
	}
	bool dug = false;
	uint h = hash3(uint(o.x), uint(o.y), p.frame);

	bool fire = false; // Fire, a blast or lava: lights what burns.
	bool lava = false;
	bool water = false;
	int acid = -1; // One acid cell in the block (it eats the rock next to it).
	uint blast_life = 0u;
	uint blast_from = BLAST_WILD; // The strongest blast's kind (blast_kind): it spreads that.
	for (int i = 0; i < 4; i++) {
		uint m = mat_of(c[i]);
		fire = fire || m == M_FIRE || m == M_BLAST || m == M_LAVA;
		lava = lava || m == M_LAVA;
		water = water || m == M_WATER;
		if (m == M_ACID) {
			acid = i;
		}
		if (m == M_BLAST) {
			if (life_of(c[i]) > blast_life) {
				blast_life = life_of(c[i]);
				blast_from = blast_kind(c[i]);
			}
		}
	}

	bool cold = is_cold_blast(blast_from);

	// Aging and reactions.
	for (int i = 0; i < 4; i++) {
		uint m = mat_of(c[i]);
		uint life = life_of(c[i]);
		uint sh = shade_of(c[i]);
		uint r = hash(h + uint(i) * 7919u);
		float rv = rand01(r);
		if (m == M_FIRE) {
			if (water && rv < 0.5) {
				c[i] = make_cell(M_SMOKE, 40u, sh);
			} else if (life <= 1u) {
				c[i] = rv < 0.4 ? make_cell(M_SMOKE, 50u, sh) : make_cell(M_EMPTY, 0u, sh);
			} else if (life <= LONG_FIRE || rv < 0.5) {
				c[i] = make_cell(m, life - 1u, sh); // Burning ground (life > LONG_FIRE) burns down at half speed.
			}
		} else if (m == M_LAVA) {
			if (water && rv < LAVA_QUENCH) {
				c[i] = with_hardness(make_cell(M_STONE, 0u, sh), HARD_ROCK); // Cooled into hard rock.
			}
		} else if (m == M_WATER && lava && rv < LAVA_QUENCH) {
			c[i] = make_cell(M_SMOKE, 40u, sh); // Boiled off.
		} else if (m == M_WATER && life > 0u) {
			if (life <= 1u) {
				c[i] = make_cell(M_EMPTY, 0u, sh);
			} else if (rv < WATER_DECAY) {
				c[i] = make_cell(m, life - 1u, sh);
			}
		} else if (m == M_ACID) {
			// Acid slowly evaporates (about 8 s from a full splash).
			if (life <= 1u) {
				c[i] = make_cell(M_EMPTY, 0u, sh);
			} else if (rv < ACID_DECAY) {
				c[i] = make_cell(m, life - 1u, sh);
			}
		} else if (acid >= 0 && (m == M_STONE || m == M_WALL) && rv < ACID_EAT * rock_ease(c[i])) {
			// Acid eats the stone or wall beside it (dirt faster, hard rock slower), and is
			// used up doing so.
			c[i] = make_cell(M_EMPTY, 0u, sh);
			uint left = life_of(c[acid]);
			c[acid] = left > ACID_EAT_COST ? make_cell(M_ACID, left - ACID_EAT_COST, shade_of(c[acid])) : make_cell(M_EMPTY, 0u, shade_of(c[acid]));
		} else if (acid >= 0 && is_debris(m) && m != M_ESSENCE && rv < ACID_EAT_PILE) {
			// Acid dissolves a pile a few units at a time, and is used up doing so.
			atomicAdd(stats[STAT_ACID_ATE], min(pile_of(c[i]), ACID_PILE_BITE));
			c[i] = bitten_pile(c[i]);
			uint left = life_of(c[acid]);
			c[acid] = left > ACID_EAT_COST ? make_cell(M_ACID, left - ACID_EAT_COST, shade_of(c[acid])) : make_cell(M_EMPTY, 0u, shade_of(c[acid]));
		} else if (m == M_BLAST) {
			// Explosions dig a crater, never below the dig floor, and never steeper than
			// CRATER_SLOPE below any neighbor: craters become bowls ground enemies can walk
			// through, not cliff-walled pits that block the flow field.
			float floor_here = max(hg[i].y, highest_neighbor(pos[i]) - CRATER_SLOPE);
			hg[i].x = min(hg[i].x, max(hg[i].x - p.dig_rate, floor_here)); // Digging never raises.
			dug = true;
			uint kind = blast_kind(c[i]);
			if (life > 1u) {
				c[i] = with_blast_kind(make_cell(m, life - 1u, sh), kind);
			} else if (is_cold_blast(kind)) {
				c[i] = with_blast_kind(make_cell(M_SMOKE, COLD_SMOKE + (r >> 8) % 15u, sh), kind);
			} else {
				c[i] = make_cell(M_FIRE, 20u + (r >> 8) % 20u, sh);
			}
		} else if (m == M_SMOKE) {
			c[i] = life <= 1u ? make_cell(M_EMPTY, 0u, sh) : with_blast_kind(make_cell(m, life - 1u, sh), blast_kind(c[i]));
		} else if (blast_life > 0u) {
			// An explosion in this block: chain into fuel, break solids, expand into open space.
			if (m == M_EXPLOSIVE || m == M_OIL) {
				c[i] = make_cell(M_BLAST, 8u, sh);
			} else if ((m == M_STONE && rv < 0.3 * rock_ease(c[i])) || (m == M_WALL && rv < 0.2)) {
				if (m == M_STONE) {
					atomicAdd(stats[rock_cell(p.size, pos[i])], rock_noise(c[i])); // A blast breaking rock is loud.
				}
				c[i] = make_cell(M_RUBBLE, 0u, sh);
			} else if (m == M_GRASS || m == M_BRUSH) {
				c[i] = cold ? make_cell(M_EMPTY, 0u, sh) : make_cell(M_FIRE, 30u, sh);
			} else if (m == M_WOOD) {
				c[i] = rv < 0.5 && !cold ? make_cell(M_FIRE, WOOD_FIRE, sh) : make_cell(M_RUBBLE, 0u, sh);
			} else if (m == M_SNOW && rv < 0.5) {
				c[i] = make_cell(M_EMPTY, 0u, sh);
			} else if (m == M_ICE) {
				c[i] = make_cell(M_WATER, 0u, sh);
			} else if ((m == M_EMPTY || m == M_SMOKE || m == M_POISON) && blast_life > 2u) {
				c[i] = with_blast_kind(make_cell(M_BLAST, blast_life - 2u, sh), blast_from);
			}
		} else if (fire) {
			if (m == M_EXPLOSIVE) {
				c[i] = make_cell(M_BLAST, 8u, sh);
			} else if (m == M_OIL && rv < 0.35) {
				c[i] = make_cell(M_FIRE, 60u, sh);
			} else if (m == M_GRASS && rv < 0.12) {
				c[i] = make_cell(M_FIRE, 30u, sh);
			} else if (m == M_BRUSH && rv < BRUSH_CATCH) {
				c[i] = make_cell(M_FIRE, BRUSH_FIRE + (r >> 8) % 8u, sh);
			} else if (m == M_WOOD && rv < WOOD_CATCH) {
				c[i] = make_cell(M_FIRE, WOOD_FIRE, sh);
			} else if (m == M_SNOW && rv < SNOW_MELT) {
				c[i] = make_cell(M_WATER, SNOW_PUDDLE, sh);
			} else if (m == M_ICE && rv < ICE_MELT) {
				c[i] = make_cell(M_WATER, 0u, sh);
			}
		} else if ((m == M_POISON || (m == M_EXPLOSIVE && life == LEAKED)) && rv < 0.0005) {
			// Poison thins out (~17 s on average), explosive gas only when a vent leaked it.
			c[i] = make_cell(M_EMPTY, 0u, sh);
		}
	}

	// Movement: pick two pairs in the block (horizontal, vertical or diagonal at random).
	// A pair settles when the heavier cell sits on higher ground; on flat ground only gases
	// drift. Liquids at the bottom of a basin have nowhere lower to go, so they rest.
	uint mode = (h >> 24) % 3u;
	ivec2 pairs[2];
	if (mode == 0u) {
		pairs = ivec2[2](ivec2(0, 1), ivec2(2, 3));
	} else if (mode == 1u) {
		pairs = ivec2[2](ivec2(0, 2), ivec2(1, 3));
	} else {
		pairs = ivec2[2](ivec2(0, 3), ivec2(1, 2));
	}
	for (int k = 0; k < 2; k++) {
		int a = pairs[k].x;
		int b = pairs[k].y;
		uint ma = mat_of(c[a]);
		uint mb = mat_of(c[b]);
		if (ma == mb || !can_swap(ma) || !can_swap(mb)) {
			continue;
		}
		float chance;
		float drop = hg[a].x - hg[b].x; // > 0: a is higher.
		if (abs(drop) <= FLAT || density(ma) == density(mb)) {
			chance = drift_chance(ma, mb);
		} else {
			bool heavy_is_a = density(ma) > density(mb);
			bool heavy_on_top = heavy_is_a == (drop > 0.0);
			chance = heavy_on_top ? settle_chance(heavy_is_a ? ma : mb, heavy_is_a ? mb : ma, abs(drop)) : 0.0;
		}
		if (chance > 0.0 && rand01(hash(h + uint(k) * 104729u)) < chance) {
			uint t = c[a];
			c[a] = c[b];
			c[b] = t;
		}
	}

	bool fade = rand01(hash(h ^ 0x5C0A7Cu)) < SCORCH_FADE;
	for (int i = 0; i < 4; i++) {
		imageStore(world, pos[i], uvec4(c[i]));
		uint burnt = mat_of(c[i]);
		if (burnt == M_FIRE || burnt == M_BLAST) {
			if (!is_vent_deco(deco_kind(imageLoad(deco, pos[i]).r))) { // Vents outlast fire.
				imageStore(deco, pos[i], uvec4(make_deco(DECO_SCORCH, 6u + (hash(h + uint(i) * 31u) & 1u))));
			}
		} else if (fade) {
			// Only blocks whose dice came up read their deco: the image stays untouched otherwise.
			uint d = imageLoad(deco, pos[i]).r;
			if (deco_kind(d) == DECO_SCORCH) {
				uint v = deco_variant(d);
				imageStore(deco, pos[i], uvec4(v > 1u ? make_deco(DECO_SCORCH, v - 1u) : DECO_NONE));
			}
		}
		if (dug) {
			imageStore(height, pos[i], vec4(hg[i], 0.0, 0.0));
		}
	}
}
