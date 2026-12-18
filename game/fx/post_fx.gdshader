shader_type canvas_item;
// Post-processing for the world view: a soft glow around bright things, then gentle color
// grading and a light vignette. Drawn by a full-screen ColorRect on its own CanvasLayer between
// the world and the HUD, so the HUD stays untouched. In 2D Godot gives the screen texture
// blurred mipmaps: sampling a coarser mip level is a cheap blur, so the glow is soft while the
// pixels themselves stay sharp.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;

group_uniforms glow;
// How bright (brightest channel) a color must be to glow.
uniform float glow_threshold : hint_range(0.0, 1.0) = 0.72;
uniform float glow_strength : hint_range(0.0, 3.0) = 0.9;
uniform vec3 glow_tint : source_color = vec3(1.0, 0.96, 0.88);

group_uniforms grading;
uniform float saturation : hint_range(0.0, 2.0) = 0.88;
uniform float contrast : hint_range(0.5, 1.5) = 1.06;
// Dark tones lean cool, bright tones warm (multipliers around 1).
uniform vec3 shadow_tint = vec3(0.94, 0.98, 1.08);
uniform vec3 highlight_tint = vec3(1.06, 1.0, 0.9);
uniform float vignette : hint_range(0.0, 1.0) = 0.25;

// The glowing part of one blurred mip level: colors past the threshold, by how far past.
vec3 bright_part(vec2 uv, float lod) {
	vec3 c = textureLod(screen_tex, uv, lod).rgb;
	float peak = max(c.r, max(c.g, c.b));
	return c * smoothstep(glow_threshold, 1.0, peak);
}

void fragment() {
	vec3 col = textureLod(screen_tex, SCREEN_UV, 0.0).rgb;

	// Glow: bright parts of three blur levels, wide ones weaker.
	vec3 glow = bright_part(SCREEN_UV, 2.0) * 0.5 + bright_part(SCREEN_UV, 3.5) * 0.35
		+ bright_part(SCREEN_UV, 5.0) * 0.25;
	col += glow * glow_strength * glow_tint;

	// Grading: a little less saturation, a little more contrast, cool shadows, warm highlights.
	float lum = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(vec3(lum), col, saturation);
	col = (col - 0.5) * contrast + 0.5;
	col *= mix(shadow_tint, highlight_tint, smoothstep(0.1, 0.8, lum));

	// Vignette: the edges darken slightly.
	float edge = length((SCREEN_UV - 0.5) * vec2(1.0, 0.8));
	col *= 1.0 - vignette * smoothstep(0.3, 0.75, edge);

	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}
