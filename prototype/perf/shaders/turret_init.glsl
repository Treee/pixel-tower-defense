#[compute]
#version 450
// Places turrets on a sunflower spiral around the core (perf test layout) with mixed kinds and rules.
#include "common.glslinc"
#include "turret_common.glslinc"

layout(local_size_x = 256) in;
layout(set = 0, binding = 7, std430) restrict writeonly buffer Turrets {
	Turret turrets[];
};

layout(push_constant, std430) uniform Params {
	ivec2 world_size;
	uint count;
	uint seed;
	float spacing;
	int kind; // Every turret this kind; -1 mixes the four (GpuWorld.spiral_kind).
	uint pad1;
	uint pad2;
} p;

void main() {
	uint idx = gl_GlobalInvocationID.x;
	if (idx >= p.count) {
		return;
	}
	uint h = hash3(idx, p.seed, 4242u);
	float r = p.spacing * sqrt(float(idx) + 30.0);
	float angle = float(idx) * 2.39996323;
	Turret t;
	t.pos = vec2(p.world_size) * 0.5 + r * vec2(cos(angle), sin(angle));
	t.kind = p.kind >= 0 ? uint(p.kind) : h % 4u;
	t.range = T_RANGE[t.kind];
	t.timer = rand01(hash(h)) * T_COOLDOWN[t.kind];
	t.mode = (h >> 8) % 2u;
	// Railguns save their shots for anything bigger than a swarm pixel.
	t.whitelist = t.kind == T_RAIL ? 0xEu : 0xFu;
	t.sight = T_SIGHT[t.kind];
	// Perf test: turrets never run dry.
	t.ammo = 1e9;
	t.ammo_add = 0.0;
	t.magazine = 1e9;
	t.ore = 0.0;
	t.ore_add = 0.0;
	t.wear = 0.0;
	t.max_hp = 0.0; // Perf test: indestructible.
	t.xp = 0.0;
	t.target = 0u;
	t.ramp = 0.0;
	t.element = 0u;
	t.element_shots = 0.0;
	t.element_add = 0.0;
	t.beam_x = 0.0;
	t.beam_y = 0.0;
	t.pad0 = 0.0;
	turrets[idx] = t;
}
