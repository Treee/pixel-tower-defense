class_name ExceptionOverlay
extends Control
## Screen-space markers over buildings in trouble (Buildings.problems), drawn by this one node
## (no node per building) at a fixed screen size, so they read at any zoom and under any
## lighting. Markers that would overlap merge into one with a count, showing the most urgent
## problem. Healthy buildings get nothing. Also places EdgeArrows for threats off screen.
## Sits under the HUD modules and ignores the mouse; only the arrows take clicks.

## The player clicked an arrow: look at [param at] (a world position).
signal locate_requested(at: Vector2)

## Markers closer than this (HUD pixels) merge.
const CLUSTER: float = 22.0
const MARKER_RADIUS: float = 8.0
## Arrows sit this far in from the edge of arrow_area.
const ARROW_INSET: float = 19.0
const PROBLEM_TOKENS: Array[StringName] = [&"danger", &"warning", &"warning", &"warning", &"secondary_text",
	&"secondary_text"]

var _problems: Array[Dictionary] = []
var _arrows: Array[EdgeArrow] = []
var _targets: Array[AlertBoard.Alert] = []
## Where arrows may go (this control's pixels): the screen less the HUD modules along its top
## and bottom, so no module covers them. Empty: the whole control.
var arrow_area: Rect2 = Rect2()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func show_problems(problems: Array[Dictionary]) -> void:
	_problems = problems


## Alerts that may need an arrow (those with arrow set and a position).
func show_threats(alerts: Array[AlertBoard.Alert]) -> void:
	_targets.clear()
	for alert: AlertBoard.Alert in alerts:
		if alert.arrow and not alert.entries.is_empty() and alert.entries[0].has("at"):
			_targets.append(alert)


func _process(_delta: float) -> void:
	queue_redraw() # The camera moves every frame; drawing a few hundred discs is cheap.
	_place_arrows()


# World position -> this control's pixels.
func _to_local() -> Transform2D:
	return get_global_transform_with_canvas().affine_inverse() * get_viewport().get_canvas_transform()


func _draw() -> void:
	if _problems.is_empty():
		return
	var to_local: Transform2D = _to_local()
	var area: Rect2 = Rect2(Vector2.ZERO, size).grow(MARKER_RADIUS)
	var points: PackedVector2Array = PackedVector2Array()
	var kinds: PackedInt32Array = PackedInt32Array()
	var lift: Vector2 = Vector2(0.0, BuildingLayout.BODY * 0.5 + 0.5)
	for item: Dictionary in _problems:
		var at: Vector2 = to_local * (item["at"] - lift) - Vector2(0.0, MARKER_RADIUS)
		if area.has_point(at):
			points.append(at)
			kinds.append(item["problem"])
	var font: Font = get_theme_default_font()
	for cluster: Dictionary in clusters(points, kinds, CLUSTER):
		var at: Vector2 = cluster["at"]
		var problem: int = cluster["problem"]
		var color: Color = get_theme_color(PROBLEM_TOKENS[problem], &"UiTokens")
		draw_circle(at, MARKER_RADIUS, Color(0.12, 0.12, 0.11, 0.9))
		draw_arc(at, MARKER_RADIUS, 0.0, TAU, 20, color, 1.0, true)
		var icon: Texture2D = UiIcons.symbol(AlertBoard.PROBLEM_SYMBOLS[problem], 1, color)
		draw_texture(icon, at - icon.get_size() * 0.5)
		if cluster["count"] > 1:
			draw_string(font, at + Vector2(MARKER_RADIUS - 1.0, -MARKER_RADIUS + 4.0), str(cluster["count"]),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 11, color)


## Merges [param points] (with their Buildings.Problem in [param kinds]) that share a
## [param cell]-sized square: [{at (the first point), problem (the most urgent), count}].
static func clusters(points: PackedVector2Array, kinds: PackedInt32Array, cell: float) -> Array[Dictionary]:
	var by_cell: Dictionary[Vector2i, Dictionary] = {}
	var result: Array[Dictionary] = []
	for i: int in points.size():
		var key: Vector2i = Vector2i((points[i] / cell).floor())
		if by_cell.has(key):
			var cluster: Dictionary = by_cell[key]
			cluster["count"] += 1
			cluster["problem"] = mini(cluster["problem"], kinds[i]) # Lower = more urgent.
		else:
			var cluster: Dictionary = {"at": points[i], "problem": kinds[i], "count": 1}
			by_cell[key] = cluster
			result.append(cluster)
	return result


## Where an arrow toward [param target] sits on [param rect]'s edge (both in the same
## pixels): on the line from the rect's middle to the target, [param inset] inside the edge.
## Returns [param target] itself when it is inside.
static func edge_point(rect: Rect2, target: Vector2, inset: float) -> Vector2:
	var inner: Rect2 = rect.grow(-inset)
	if inner.has_point(target):
		return target
	var middle: Vector2 = inner.get_center()
	var toward: Vector2 = target - middle
	var half: Vector2 = inner.size * 0.5
	var scale_x: float = half.x / absf(toward.x) if toward.x != 0.0 else INF
	var scale_y: float = half.y / absf(toward.y) if toward.y != 0.0 else INF
	return middle + toward * minf(minf(scale_x, scale_y), 1.0)


func _place_arrows() -> void:
	var to_local: Transform2D = _to_local()
	var screen: Rect2 = Rect2(Vector2.ZERO, size)
	var area: Rect2 = arrow_area if arrow_area.has_area() else screen
	var used: int = 0
	for alert: AlertBoard.Alert in _targets:
		var world: Vector2 = alert.entries[0]["at"]
		var at: Vector2 = to_local * world
		if screen.has_point(at):
			continue # On screen: no arrow.
		if used >= _arrows.size():
			var made: EdgeArrow = EdgeArrow.new()
			made.pressed.connect(locate_requested.emit)
			add_child(made)
			_arrows.append(made)
		var arrow: EdgeArrow = _arrows[used]
		used += 1
		var spot: Vector2 = edge_point(area, at, ARROW_INSET)
		arrow.position = spot - arrow.size * 0.5
		arrow.direction = (at - spot).angle()
		arrow.target = world
		arrow.color = get_theme_color(AlertStrip.SEVERITY_TOKENS[alert.severity], &"UiTokens")
		arrow.icon = UiIcons.symbol(alert.symbol, 1, arrow.color)
		arrow.tooltip_text = "%s\nClick to look there" % alert.title
		arrow.show()
		arrow.queue_redraw()
	for i: int in range(used, _arrows.size()):
		_arrows[i].hide()
