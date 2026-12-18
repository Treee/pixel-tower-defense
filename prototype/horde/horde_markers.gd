class_name HordeMarkers
extends Node2D
## Draws what the field texture doesn't: flamethrowers (body, HP bar), spawn points and the
## brush circle under the cursor. World coordinates are sim pixels.

const FLAMER_COLOR: Color = Color(1.0, 0.55, 0.15)
const SOURCE_COLOR: Color = Color(0.8, 0.2, 0.6, 0.6)
const BRUSH_COLOR: Color = Color(1.0, 1.0, 1.0, 0.35)

var flamers: PackedVector4Array = PackedVector4Array()
var flamer_hp: float = 100.0
var sources: PackedVector2Array = PackedVector2Array()
var brush_at: Vector2 = Vector2.ZERO
var brush_radius: float = 8.0


func _draw() -> void:
	for source: Vector2 in sources:
		draw_arc(source, 7.0, 0.0, TAU, 24, SOURCE_COLOR, 1.0)
	for f: Vector4 in flamers:
		if f.w <= 0.0:
			continue
		var at: Vector2 = Vector2(f.x, f.y)
		draw_arc(at, f.z, 0.0, TAU, 48, Color(FLAMER_COLOR, 0.12), 0.5)
		draw_rect(Rect2(at - Vector2(1.5, 1.5), Vector2(3.0, 3.0)), FLAMER_COLOR)
		var share: float = clampf(f.w / flamer_hp, 0.0, 1.0)
		draw_rect(Rect2(at + Vector2(-2.0, -3.5), Vector2(4.0 * share, 0.7)), Color(0.4, 1.0, 0.4))
	draw_arc(brush_at, brush_radius, 0.0, TAU, 32, BRUSH_COLOR, 0.5)
