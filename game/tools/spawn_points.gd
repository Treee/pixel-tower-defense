class_name SpawnPoints
extends Node2D
## Debug sandbox: spots on the map where the spawn controller sends its group ("Where: Spawn
## points" in the debug panel's Spawns tab). Main adds and removes them from map clicks; drawn
## as numbered rings over the world until cleared.

## The points changed (added, removed, cleared).
signal changed(count: int)

## How close a right click must be to a point to remove it (world pixels).
@export var pick_radius: float = 10.0
@export var color: Color = Color(1.0, 0.35, 0.25)

var points: PackedVector2Array = PackedVector2Array()


## Adds a point at [param at] (world position).
func add(at: Vector2) -> void:
	points.append(at)
	_changed()


## Removes the point nearest [param at] within [member pick_radius]; returns whether one went.
func remove_near(at: Vector2) -> bool:
	var best: int = -1
	var best_distance: float = pick_radius
	for i: int in points.size():
		var distance: float = points[i].distance_to(at)
		if distance <= best_distance:
			best = i
			best_distance = distance
	if best < 0:
		return false
	points.remove_at(best)
	_changed()
	return true


func clear() -> void:
	points.clear()
	_changed()


func _changed() -> void:
	queue_redraw()
	changed.emit(points.size())


func _draw() -> void:
	var font: Font = ThemeDB.fallback_font
	for i: int in points.size():
		draw_arc(points[i], 4.0, 0.0, TAU, 20, color, 1.0)
		draw_line(points[i] + Vector2(-2, 0), points[i] + Vector2(2, 0), color, 1.0)
		draw_line(points[i] + Vector2(0, -2), points[i] + Vector2(0, 2), color, 1.0)
		draw_string(font, points[i] + Vector2(5, -4), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, color)
