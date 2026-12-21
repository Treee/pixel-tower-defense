#[compute]
#version 450
// The world probe (GpuWorld.probe_at / probe_follow): what is under the cursor, for the hover
// readouts and the enemy card. Stage 0 runs over every agent and keeps the nearest living,
// visible enemy (not a nest or den) within reach of the probe point; stage 1 (one thread)
// copies the world cell there, its visibility bits, that enemy's record and the followed
// enemy's record into the result words the CPU reads back, then resets the search.
#include "common.glslinc"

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
// all ones = none), 1 world cell, 2 visibility bits, 3 hovered index + 1, 4-11 its record,
// 12 its status bits (bit k = status k active), 13 followed index + 1, 14-21 its record, 22 its
// status bits.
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

layout(push_constant, std430) uniform Params {
	ivec2 size;
	vec2 at; // The probe point in world pixels.
	float reach; // How far past an enemy's body edge the point may be.
	uint agent_count;
	uint structures; // Agents below this index are nests and dens: never hovered.
	uint stage;
	int follow; // The followed agent's index, or -1.
	uint pad0;
	uint pad1;
	uint pad2;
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

void main() {
	uint i = gl_GlobalInvocationID.x;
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
	words[2] = inside ? imageLoad(vis, cell).r : 0u;
	words[3] = key == NONE ? 0u : (key & 0xFFFFu) + 1u;
	if (key != NONE) {
		copy_agent(key & 0xFFFFu, 4u);
	}
	bool follows = p.follow >= 0 && uint(p.follow) < p.agent_count;
	words[13] = follows ? uint(p.follow) + 1u : 0u;
	if (follows) {
		copy_agent(uint(p.follow), 14u);
	}
}
