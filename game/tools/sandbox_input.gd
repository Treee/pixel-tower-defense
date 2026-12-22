class_name SandboxInput
extends Node
## World clicks for the debug sandbox tools: painting materials (map builder), spawning
## enemies where the player clicks and placing spawn points (spawn controller). Sits after BuildController in the tree,
## so it sees mouse input first (unhandled input runs from the last child up) and takes it
## while a tool is on. Only signals; main applies the paint and the spawns.

## Paint [param material] (PixelMaterial id, plus pile units × 256 and the force bit) in a
## circle of [param radius] cells around [param cell].
signal painted(cell: Vector2i, radius: int, material: int)
## The player clicked [param at] (world position) while click-to-spawn is on.
signal spawn_clicked(at: Vector2)
## The player left-clicked ([param add] true) or right-clicked [param at] while placing spawn
## points: add a point there, or remove the nearest.
signal point_clicked(at: Vector2, add: bool)

enum Tool { NONE, PAINT, SPAWN, POINTS }

var tool: Tool = Tool.NONE
## Material for the left button; the right button paints [member erase_material].
var paint_material: int = PixelMaterial.BEDROCK
var erase_material: int = PixelMaterial.EMPTY
var radius: int = 3

var _painting: int = 0 # 0 none, 1 painting, 2 erasing
var _last_cell: Vector2i = Vector2i(-1, -1)


func _unhandled_input(event: InputEvent) -> void:
	if tool == Tool.NONE or not event is InputEventMouse:
		return
	var at: Vector2 = _world_position(event as InputEventMouse)
	if tool == Tool.SPAWN:
		if event.is_action_pressed("place"):
			spawn_clicked.emit(at)
			get_viewport().set_input_as_handled()
		return
	if tool == Tool.POINTS:
		if event.is_action_pressed("place") or event.is_action_pressed("cancel"):
			point_clicked.emit(at, event.is_action_pressed("place"))
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("place") or event.is_action_pressed("cancel"):
		_painting = 1 if event.is_action_pressed("place") else 2
		_last_cell = Vector2i(-1, -1)
		_paint_to(Vector2i(at.floor()))
		get_viewport().set_input_as_handled()
	elif (event.is_action_released("place") and _painting == 1) or (event.is_action_released("cancel") and _painting == 2):
		_painting = 0
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _painting != 0:
		_paint_to(Vector2i(at.floor()))
		get_viewport().set_input_as_handled()


# Paints a stroke from the last painted cell to [param cell], so fast drags leave no gaps.
func _paint_to(cell: Vector2i) -> void:
	var material: int = paint_material if _painting == 1 else erase_material
	if _last_cell.x < 0:
		painted.emit(cell, radius, material)
	else:
		var steps: int = maxi(1, ceili(Vector2(cell - _last_cell).length() / maxf(radius, 1.0)))
		for i: int in range(1, steps + 1):
			painted.emit(Vector2i(Vector2(_last_cell).lerp(Vector2(cell), float(i) / steps).round()), radius, material)
	_last_cell = cell


# Where [param event] points in the world (the camera's canvas transform, from the event so
# simulated input works too).
func _world_position(event: InputEventMouse) -> Vector2:
	return get_viewport().get_canvas_transform().affine_inverse() * event.position
