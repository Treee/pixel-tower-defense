#[compute]
#version 450
// Hidden things on the surface (phase 5; DESIGN.md "Phase 5 decisions") and gas vents
// (DESIGN.md "Gas vents", 2026-12-28). Modes:
// - BURST (every POCKET_TICKS ticks): a hazard pocket's pixels (DECO_POCKET_* in the deco image,
//   stamped by world_generate.glsl) burst into their gas. A pixel in rock bursts once a neighbor
//   is open to the air (dug, blasted, eaten by acid, chewed by a digger); a floor pixel bursts
//   under a building, in or beside fire or a blast, under rubble, or by chance under the horde
//   (more likely the bigger the stack). A pixel next to a burst one bursts too, so a whole pocket
//   goes within a fraction of a second. A burst pixel becomes its gas and keeps a stain.
//   The same pass lets vents (DECO_VENT_*) leak: each open throat pixel turns into the vent's
//   material by chance, at the material's own rate, for good. Leaked gas carries LEAKED in its
//   life byte, so it fades (world_step.glsl) and doesn't count as a burst neighbor.
// - DEN (when a den is placed or wakes): stamps cracks round a den within the push's box, glowing
//   while it sleeps, or turns the glow off.
// - STAMP (tests and debugging, GpuWorld.debug_stamp_pocket): every pixel within the radius
//   becomes pocket kind [code]value[/code], whatever its material; a vent kind stamps one vent and
//   clears the floor in its opening (rock stays, and seals it).
// - TAP (an extractor was finished on a vent, GpuWorld.tap_vent): the sealed pocket round the vent
//   drains into it without bursting; only the stain is left.
// - RELEASE (an extractor was wrecked, GpuWorld.burst_vent): the open floor within the radius
//   fills with the vent's gas, which fades like leaked gas. In both [code]value[/code] is the vent's kind.
// A building on a vent's throat (only an extractor can stand there) stops its leak.
// Each pixel writes only itself; reading a neighbor another thread just changed only shifts a
// burst by one check.
#include "common.glslinc"
#include "deco.glslinc"

layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0, r32ui) uniform restrict uimage2D world;
layout(set = 0, binding = 1, r8ui) uniform restrict uimage2D deco;
// Building footprints (slot + 1; occupancy.glsl).
layout(set = 0, binding = 2, r32ui) uniform restrict readonly uimage2D occupancy;
// The pixel horde's stacks (horde_common.glslinc: count in bits 0-7); the ground layer comes first.
layout(set = 0, binding = 3, std430) restrict readonly buffer HordeCells {
	uint cells[];
};

layout(push_constant, std430) uniform Params {
	ivec2 size;
	uint mode;
	uint frame;
	ivec2 origin; // All but BURST: the box's corner (the dispatch covers the box only).
	vec2 den_pos; // All but BURST: the middle, in world px.
	float den_radius; // DEN: how far the cracks reach; STAMP, TAP, RELEASE: the radius.
	uint value; // DEN: 1 = stamp glowing cracks, 0 = put their glow out; STAMP, TAP, RELEASE: the deco kind.
	uint horde; // BURST: 1 = the horde's cells exist (GpuWorld.pixel_horde).
	uint pad1;
} p;

const uint MODE_BURST = 0u;
const uint MODE_DEN = 1u;
const uint MODE_STAMP = 2u;
const uint MODE_TAP = 3u;
const uint MODE_RELEASE = 4u;

// Chance per check (POCKET_TICKS ticks) and enemy in the stack on a floor pocket pixel that it
// bursts: one walker crossing rarely sets a pocket off, a stream surely does.
const float TRAMPLE_CHANCE = 0.01;

// How many px of its material a whole vent leaks a second. A cloud holds about rate x how long
// the gas lasts (~17 s for both; world_step.glsl). A new vent material needs a row in both.
float vent_rate(uint kind) { return kind == DECO_VENT_GAS ? 1.0 : 2.0; }
uint vent_material(uint kind) { return kind == DECO_VENT_GAS ? M_EXPLOSIVE : M_POISON; }
const float THROAT_PIXELS = 9.0;
const float CHECKS_PER_SECOND = 30.0; // 60 ticks a second, one check every POCKET_TICKS (2).

const ivec2 NEIGHBORS[4] = ivec2[4](ivec2(1, 0), ivec2(-1, 0), ivec2(0, 1), ivec2(0, -1));

// What seals a rock pocket: the ground closed round it.
bool is_sealing(uint m) {
	return m == M_STONE || m == M_ORE || m == M_BEDROCK || m == M_WALL || m == M_WOOD;
}

// Whether air (or the gas of a burst neighbor) touches the rock pixel [param g].
bool rock_open(ivec2 g) {
	for (int k = 0; k < 4; k++) {
		ivec2 n = g + NEIGHBORS[k];
		if (n.x < 0 || n.y < 0 || n.x >= p.size.x || n.y >= p.size.y) {
			continue;
		}
		if (!is_sealing(mat_of(imageLoad(world, n).r))) {
			return true;
		}
	}
	return false;
}

void vent(ivec2 g, uint d) {
	uint kind = deco_kind(d);
	uint c = imageLoad(world, g).r;
	uint m = mat_of(c);
	if (m == M_STONE || m == M_ORE) {
		// Sealed in a rock pocket: opens with it, and leaks from then on.
		if (rock_open(g)) {
			imageStore(world, g, uvec4(make_cell(vent_material(kind), 0u, shade_of(c))));
		}
		return;
	}
	// Only into free air: gas still in the throat, a pile, a liquid or fire holds it back.
	if (m != M_EMPTY || deco_variant(d) != VENT_THROAT) {
		return;
	}
	if (imageLoad(occupancy, g).r != 0u) {
		return; // An extractor takes the gas.
	}
	float chance = vent_rate(kind) / (THROAT_PIXELS * CHECKS_PER_SECOND);
	if (rand01(hash3(uint(g.x), uint(g.y), p.frame + 0x51A7u)) < chance) {
		imageStore(world, g, uvec4(make_cell(vent_material(kind), LEAKED, shade_of(c))));
	}
}

void burst(ivec2 g) {
	uint d = imageLoad(deco, g).r;
	uint kind = deco_kind(d);
	if (is_vent_deco(kind)) {
		vent(g, d);
		return;
	}
	if (!is_pocket_deco(kind)) {
		return;
	}
	uint gas = kind == DECO_POCKET_GAS ? M_EXPLOSIVE : M_POISON;
	uint c = imageLoad(world, g).r;
	uint m = mat_of(c);
	bool open = false;
	if (is_sealing(m)) {
		open = rock_open(g);
	} else {
		bool hot = m == M_FIRE || m == M_BLAST || m == M_LAVA;
		open = hot || is_debris(m) || imageLoad(occupancy, g).r != 0u;
		for (int k = 0; k < 4 && !open; k++) {
			ivec2 n = g + NEIGHBORS[k];
			if (n.x < 0 || n.y < 0 || n.x >= p.size.x || n.y >= p.size.y) {
				continue;
			}
			uint nc = imageLoad(world, n).r;
			uint nm = mat_of(nc);
			// Fire beside it, or a neighbor that already burst (its gas, no pocket left
			// there; not what a vent leaked).
			open = nm == M_FIRE || nm == M_BLAST || nm == M_LAVA
				|| (nm == gas && life_of(nc) != LEAKED && !is_pocket_deco(deco_kind(imageLoad(deco, n).r)));
		}
		if (!open && p.horde != 0u) {
			uint stack = cells[g.y * p.size.x + g.x] & 0xFFu;
			open = stack > 0u && rand01(hash3(uint(g.x), uint(g.y), p.frame + 0x9E37u)) < TRAMPLE_CHANCE * float(stack);
		}
	}
	if (!open) {
		return;
	}
	// Fire stays (it lights the gas next pass); everything else gives way to the gas.
	if (m != M_FIRE && m != M_BLAST) {
		imageStore(world, g, uvec4(make_cell(gas, 0u, shade_of(c))));
	}
	uint stain = kind == DECO_POCKET_GAS ? DECO_STAIN_GAS : DECO_STAIN_POISON;
	imageStore(deco, g, uvec4(make_deco(stain, max(deco_variant(d), 2u))));
}

// An extractor drains the pocket pixel [param g] of its vent's gas: only the stain stays.
void tap(ivec2 g) {
	uint d = imageLoad(deco, g).r;
	bool explosive = p.value == DECO_VENT_GAS;
	if (deco_kind(d) == (explosive ? DECO_POCKET_GAS : DECO_POCKET_POISON)) {
		imageStore(deco, g, uvec4(make_deco(explosive ? DECO_STAIN_GAS : DECO_STAIN_POISON, max(deco_variant(d), 2u))));
	}
}

// The gas a wrecked extractor lets out. Piles, liquids, rock and fire stay (fire lights it).
void release(ivec2 g) {
	uint c = imageLoad(world, g).r;
	if (mat_of(c) == M_EMPTY || mat_of(c) == M_GRASS) {
		imageStore(world, g, uvec4(make_cell(vent_material(p.value), LEAKED, shade_of(c))));
	}
}

// Cracks round a den: a few jagged rays out from its rim (angle noise), deeper near the den.
void den_cracks(ivec2 g) {
	vec2 o = vec2(g) + 0.5 - p.den_pos;
	float dist = length(o);
	if (dist > p.den_radius || dist < 3.0) {
		return;
	}
	uint c = imageLoad(world, g).r;
	uint m = mat_of(c);
	uint d = imageLoad(deco, g).r;
	uint kind = deco_kind(d);
	if (p.value == 0u) {
		if (kind == DECO_DEN_CRACK && deco_variant(d) >= 4u) {
			imageStore(deco, g, uvec4(make_deco(DECO_DEN_CRACK, deco_variant(d) - 4u)));
		}
		return;
	}
	bool floor_px = m == M_EMPTY || m == M_GRASS || m == M_BRUSH || m == M_SNOW || m == M_MUD || is_debris(m);
	if (!floor_px || is_pocket_deco(kind) || is_vent_deco(kind)) {
		return;
	}
	// Rays: the angle wobbles with distance so each crack zig-zags; RAYS of them round the den.
	const float RAYS = 9.0;
	float ang = atan(o.y, o.x) / 6.2831853 * RAYS;
	ang += (value_noise(vec2(dist * 2.0, 0.0) + p.den_pos, 3.0) - 0.5) * 0.9;
	// Distance in px to the nearest ray's middle line, and the crack's half width there (thinner
	// farther out).
	float off_px = abs(fract(ang + 0.5) - 0.5) * 6.2831853 * dist / RAYS;
	float half_width = mix(1.1, 0.5, dist / p.den_radius);
	// Not every ray runs the whole way: each has its own length.
	float ray = floor(ang + 0.5);
	float ray_len = p.den_radius * (0.45 + 0.55 * rand01(hash3(uint(ray + 64.0), uint(p.den_pos.x), uint(p.den_pos.y))));
	if (off_px > half_width || dist > ray_len) {
		return;
	}
	uint depth = dist < p.den_radius * 0.5 ? 3u : (dist < p.den_radius * 0.75 ? 2u : 1u);
	imageStore(deco, g, uvec4(make_deco(DECO_DEN_CRACK, depth + 4u)));
}

void main() {
	ivec2 g = ivec2(gl_GlobalInvocationID.xy) + (p.mode == MODE_BURST ? ivec2(0) : p.origin);
	if (g.x < 0 || g.y < 0 || g.x >= p.size.x || g.y >= p.size.y) {
		return;
	}
	if (p.mode == MODE_BURST) {
		burst(g);
	} else if (p.mode == MODE_STAMP) {
		float dist = distance(vec2(g) + 0.5, p.den_pos);
		if (dist < p.den_radius && is_vent_deco(p.value)) {
			imageStore(deco, g, uvec4(make_vent(p.value, dist)));
			uint c = imageLoad(world, g).r;
			if (!is_solid(mat_of(c))) {
				imageStore(world, g, uvec4(make_cell(M_EMPTY, 0u, shade_of(c))));
			}
		} else if (dist < p.den_radius) {
			imageStore(deco, g, uvec4(make_deco(p.value, 6u)));
		}
	} else if (p.mode == MODE_TAP || p.mode == MODE_RELEASE) {
		if (distance(vec2(g) + 0.5, p.den_pos) < p.den_radius) {
			if (p.mode == MODE_TAP) {
				tap(g);
			} else {
				release(g);
			}
		}
	} else {
		den_cracks(g);
	}
}
