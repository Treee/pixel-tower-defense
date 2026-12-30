shader_type canvas_item;
// Shows what it is drawn with only over ground the player has seen (map overlays while
// undiscovered ground is black; MapOverlays.known_ground_material).

// GpuWorld.memory_texture: alpha 1 where the ground was ever seen.
uniform sampler2D memory : filter_nearest, repeat_disable;
// Share of the map per unit of the node's own coordinates.
uniform vec2 map_per_unit = vec2(1.0);

varying vec2 map_uv;

void vertex() {
	map_uv = VERTEX * map_per_unit;
}

void fragment() {
	COLOR.a *= step(0.5, texture(memory, map_uv).a);
}
