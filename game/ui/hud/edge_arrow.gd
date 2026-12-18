class_name EdgeArrow
extends Control
## A clickable arrow at the screen's edge pointing at something off screen (the core under
## attack, a den that woke): an icon in a disc with a pointer toward the target. Click to look
## there. ExceptionOverlay places and reuses them.

## The player clicked it: look at [param at] (a world position).
signal pressed(at: Vector2)

const RADIUS: float = 11.0

var target: Vector2 = Vector2.ZERO
var direction: float = 0.0
var color: Color = Color.WHITE
var icon: Texture2D


func _init() -> void:
	custom_minimum_size = Vector2(RADIUS, RADIUS) * 2.0
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func _draw() -> void:
	var middle: Vector2 = size * 0.5
	var ahead: Vector2 = Vector2.from_angle(direction)
	var side: Vector2 = ahead.orthogonal()
	draw_colored_polygon(PackedVector2Array([middle + ahead * (RADIUS + 7.0), middle + side * 6.0 + ahead * (RADIUS - 2.0),
		middle - side * 6.0 + ahead * (RADIUS - 2.0)]), color)
	draw_circle(middle, RADIUS, Color(0.12, 0.12, 0.11, 0.92))
	draw_arc(middle, RADIUS, 0.0, TAU, 24, color, 1.5, true)
	if icon != null:
		draw_texture(icon, middle - icon.get_size() * 0.5)


func _gui_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		pressed.emit(target)
		accept_event()
