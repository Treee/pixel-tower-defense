#[compute]
#version 450
// The world probe (GpuWorld.probe_at / probe_follow): what is under the cursor, for the hover
// readouts and the enemy card. Stage 0 runs over every agent and keeps the nearest living,
// visible enemy (not a nest or den) within reach of the probe point; stage 1 (one thread)
// copies the world cell there, its visibility bits, that enemy's record and the followed
// enemy's record into the result words the CPU reads back, then resets the search. Stage 1
// also finds the nearest visible pixel horde stack within reach. Stage 2 runs first, over every
// turret slot: when the cell is marked rock, can the turrets in range dig that high (dig_ceiling)?
#include "common.glslinc"
#include "turret_common.glslinc"

layout(local_size_x = 256) in;

struct Agent {
	vec2 pos;
	vec2 dir;
	float hp;
	uint kind;
	uint seed;
	uint variant;
};
layout(set = 0, binding = 0, std430) restrict readonly buffer Agents {
	Agent agents[];
};
layout(set = 0, binding = 1, r32ui) uniform restrict readonly uimage2D world;
layout(set = 0, binding = 2, r32ui) uniform restrict readonly uimage2D vis;
// Result words (ProbeResult in probe_result.gd): 0 search key (nearest distance << 16 | index,
// all ones = none), 1 world cell, 2 visibility bits (bit 2: seen at some point), 3 hovered index + 1, 4-11 its record,
// 12 its status bits (bit k = status k active), 13 followed index + 1, 14-21 its record, 22 its
// status bits, 23 the nearest horde stack's cell (0 = none), 24 its pixel (x | y << 16), 25 the
// status bits of its ground, 26 stage 2's scratch (DIG_* bits), 27 1 = marked rock in range of a
// turret but too high for every one of them.
layout(set = 0, binding = 3, std430) restrict buffer Probe {
	uint words[];
};
layout(set = 0, binding = 4, std430) restrict readonly buffer Variants {
	uint spawn_counts[VARIANT_SLOTS];
	Variant variants[];
};

// Enemy status (see common.glslinc): only read, for the status bits.
layout(set = 0, binding = 5, std430) restrict readonly buffer AgentStatus {
	uint agent_status[];
};

// The pixel horde (horde.glsl): a cell per pixel and layer (count bits 0-7; ground slice, then the
// air, then underground: HL_* in horde_common.glslinc) and HORDE_STATUS_WORDS status words per
// cell (status k = byte k % 4 of word k / 4). Read only when p.horde is 1 (otherwise tiny stand-ins
// are bound). Hidden diggers underground are never found.
layout(set = 0, binding = 6, std430) restrict readonly buffer HordeCells { uint horde_cells[]; };
layout(set = 0, binding = 7, std430) restrict readonly buffer HordeStatus { uint horde_status[]; };
const uint PROBE_HORDE_STATUS_WORDS = 2u;

layout(set = 0, binding = 8, std430) restrict readonly buffer Turrets { Turret turrets[]; };
layout(set = 0, binding = 9, rg32f) uniform restrict readonly image2D height;
// Remembered terrain colors (world_render.glsl): alpha 1 = seen at some point.
layout(set = 0, binding = 10, rgba8) uniform restrict readonly image2D memory;
const uint VIS_REMEMBERED = 4u; // Mirrored in ProbeResult.
const uint DIG_REACHED = 1u; // A turret in range can dig the cell.
const uint DIG_TOO_HIGH = 2u; // A turret in range stands too low for it.

layout(push_constant, std430) uniform Params {
	ivec2 size;
	vec2 at; // The probe point in world pixels.
	float reach; // How far past an enemy's body edge the point may be.
	uint agent_count;
	uint structures; // Agents below this index are nests and dens: never hovered.
	uint stage;
	int follow; // The followed agent's index, or -1.
	uint horde; // 1 = the pixel horde is on (its buffers are world sized).
	uint turret_count; // Turret slots in use.
	float range_scale[5]; // Range upgrades per turret kind.
} p;

const uint NONE = 0xFFFFFFFFu;

void copy_agent(uint index, uint first) {
	Agent a = agents[index];
	words[first] = floatBitsToUint(a.pos.x);
	words[first + 1u] = floatBitsToUint(a.pos.y);
	words[first + 2u] = floatBitsToUint(a.dir.x);
	words[first + 3u] = floatBitsToUint(a.dir.y);
	words[first + 4u] = floatBitsToUint(a.hp);
	words[first + 5u] = a.kind;
	words[first + 6u] = a.seed;
	words[first + 7u] = a.variant;
	uint bits = 0u;
	for (uint k = 0u; k < ST_COUNT; k++) {
		bits |= agent_status[index * AGENT_STATUS_WORDS + k] > 0u ? 1u << k : 0u;
	}
	words[first + 8u] = bits;
}

// The nearest seen horde stack within [param r] px of the probe point into words 23-25.
void find_stack(uint r) {
	words[23] = 0u;
	words[24] = 0u;
	words[25] = 0u;
	if (p.horde == 0u) {
		return;
	}
	ivec2 center = ivec2(floor(p.at));
	float best = float(r) + 1.0;
	uint layer_size = uint(p.size.x * p.size.y);
	// The air first: a flock over a ground stream wins a tie.
	for (uint l = 2u; l-- > 0u;) {
		for (int y = -int(r); y <= int(r); y++) {
			for (int x = -int(r); x <= int(r); x++) {
				ivec2 c = center + ivec2(x, y);
				if (any(lessThan(c, ivec2(0))) || any(greaterThanEqual(c, p.size))) {
					continue;
				}
				uint index = l * layer_size + uint(c.y * p.size.x + c.x);
				uint cell = horde_cells[index];
				float d = distance(vec2(c) + 0.5, p.at);
				// The air is seen by fog bit 1, the ground by bit 0.
				uint seen_bit = l == 1u ? 2u : 1u;
				if ((cell & 0xFFu) == 0u || d >= best || (imageLoad(vis, c).r & seen_bit) == 0u) {
					continue;
				}
				best = d;
				uint bits = 0u;
				for (uint k = 0u; k < ST_COUNT; k++) {
					uint w = horde_status[index * PROBE_HORDE_STATUS_WORDS + k / 4u];
					bits |= ((w >> ((k % 4u) * 8u)) & 0xFFu) > 0u ? 1u << k : 0u;
				}
				words[23] = cell;
				words[24] = uint(c.x) | (uint(c.y) << 16);
				words[25] = bits;
			}
		}
	}
}

// Stage 2 for turret slot [param i].
void check_dig(uint i) {
	ivec2 cell = ivec2(floor(p.at));
	if (i >= p.turret_count || any(lessThan(cell, ivec2(0))) || any(greaterThanEqual(cell, p.size))) {
		return;
	}
	uint c = imageLoad(world, cell).r;
	if (!is_marked(c) || !is_wearable(mat_of(c))) {
		return;
	}
	Turret t = turrets[i];
	if (t.kind >= T_UTILITY || is_wrecked(t) || distance(t.pos, vec2(cell) + 0.5) > t.range * p.range_scale[t.kind]) {
		return;
	}
	float own_h = imageLoad(height, clamp(ivec2(t.pos), ivec2(0), p.size - 1)).r;
	atomicOr(words[26], imageLoad(height, cell).r <= dig_ceiling(own_h) ? DIG_REACHED : DIG_TOO_HIGH);
}

void main() {
	uint i = gl_GlobalInvocationID.x;
	if (p.stage == 2u) {
		check_dig(i);
		return;
	}
	if (p.stage == 0u) {
		if (i < p.structures || i >= p.agent_count) {
			return;
		}
		Agent a = agents[i];
		if (a.hp <= 0.0) {
			return;
		}
		ivec2 cell = clamp(ivec2(a.pos), ivec2(0), p.size - 1);
		if ((imageLoad(vis, cell).r & 1u) == 0u) {
			return; // Hidden by fog: the player can't see it, so it can't be hovered.
		}
		float d = max(distance(a.pos, p.at) - float(body_size(variants[a.variant])) * 0.5, 0.0);
		if (d <= p.reach) {
			atomicMin(words[0], (min(uint(d * 64.0), 0xFFFFu) << 16) | (i & 0xFFFFu));
		}
		return;
	}
	if (i != 0u) {
		return;
	}
	uint key = words[0];
	words[0] = NONE; // Ready for the next probe.
	ivec2 cell = ivec2(floor(p.at));
	bool inside = all(greaterThanEqual(cell, ivec2(0))) && all(lessThan(cell, p.size));
	words[1] = inside ? imageLoad(world, cell).r : 0u;
	words[2] = inside ? imageLoad(vis, cell).r | (imageLoad(memory, cell).a > 0.0 ? VIS_REMEMBERED : 0u) : 0u;
	words[3] = key == NONE ? 0u : (key & 0xFFFFu) + 1u;
	if (key != NONE) {
		copy_agent(key & 0xFFFFu, 4u);
	}
	find_stack(4u);
	words[27] = words[26] == DIG_TOO_HIGH ? 1u : 0u;
	words[26] = 0u; // Ready for the next probe.
	bool follows = p.follow >= 0 && uint(p.follow) < p.agent_count;
	words[13] = follows ? uint(p.follow) + 1u : 0u;
	if (follows) {
		copy_agent(uint(p.follow), 14u);
	}
}
