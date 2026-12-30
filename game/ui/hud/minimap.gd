class_name Minimap
extends PanelContainer
## The bottom-left minimap: the world's own rendered texture (GpuWorld.texture) scaled down, so
## it shows exactly what the player knows: fog hides what it hides on the map, enemies show only
## where they are seen. Over it, the active map overlay's field (MapOverlays), then the camera's view as a frame and the threats with a position
## (alerts with an arrow) as dots. Click or drag on it to look there.

## The player clicked or dragged on the map: look at [param at] (a world position).
signal navigate_requested(at: Vector2)

const VIEW_COLOR: Color = Color(1.0, 1.0, 1.0, 0.85)
const THREAT_RADIUS: float = 3.0
## How long a front's arrowhead is, in the picture's pixels.
const FRONT_SIZE: float = 9.0

var _world_size: float = 1.0
var _view: Rect2 = Rect2()
var _threats: Array[Dictionary] = [] # {at, color}
var _fronts: Array[Vector2] = []
var _dragging: bool = false
var _field: Texture2D
var _field_cell: float = 1.0
var _field_tint: Color = Color.WHITE

@onready var picture: TextureRect = %Picture
@onready var field_layer: Control = %Field
@onready var marks_layer: Control = %Marks


func _ready() -> void:
	picture.gui_input.connect(_on_picture_input)
	# Drawn from here through their draw signals: the overlay's field, and over it the marks. The
	# field has a node of its own so it can be hidden on undiscovered ground.
	field_layer.draw.connect(_draw_field)
	marks_layer.draw.connect(_draw_marks)
	field_layer.resized.connect(_fit_field_material)


## Hands down the world's texture and size (world pixels on a side).
func setup(texture: Texture2D, world_size: int) -> void:
	picture.texture = texture
	_world_size = maxf(world_size, 1.0)


## The camera's view, in world pixels.
func show_view(view: Rect2) -> void:
	if view != _view:
		_view = view
		marks_layer.queue_redraw()


## Threat alerts (AlertBoard.Alert with arrow set and a position) as dots.
func show_threats(alerts: Array[AlertBoard.Alert]) -> void:
	_threats.clear()
	for alert: AlertBoard.Alert in alerts:
		if alert.arrow and not alert.entries.is_empty() and alert.entries[0].has("at"):
			_threats.append({"at": alert.entries[0]["at"],
				"color": get_theme_color(AlertStrip.SEVERITY_TOKENS[alert.severity], &"UiTokens")})
	marks_layer.queue_redraw()


## The fronts on the map's edge enemies come from: arrowheads pointing at the core, all run long.
func show_fronts(places: Array[Vector2]) -> void:
	_fronts = places
	marks_layer.queue_redraw()


## The active overlay's field picture (null for none): [param cell] world pixels a texel, from
## the world's top left, drawn with [param tint]. Updates to the texture show by themselves.
func show_field(texture: Texture2D, cell: float, tint: Color) -> void:
	_field = texture
	_field_cell = cell
	_field_tint = tint
	field_layer.queue_redraw()


## Hides the overlay's field on ground never seen, by [param memory] (GpuWorld.memory_texture);
## null shows it everywhere.
func hide_undiscovered(memory: Texture2D) -> void:
	field_layer.material = MapOverlays.known_ground_material(memory, Vector2.ONE) if memory != null else null
	_fit_field_material()


func _fit_field_material() -> void:
	var made: ShaderMaterial = field_layer.material as ShaderMaterial
	if made != null:
		made.set_shader_parameter(&"map_per_unit", Vector2.ONE / field_layer.size.max(Vector2.ONE))


## World position -> the picture's pixels, and back.
func to_map(world: Vector2) -> Vector2:
	return world / _world_size * picture.size


func to_world(map: Vector2) -> Vector2:
	return (map / picture.size * _world_size).clamp(Vector2.ZERO, Vector2.ONE * _world_size)


func _draw_field() -> void:
	if _field != null:
		var covered: Vector2 = to_map(Vector2(_field.get_size()) * _field_cell)
		field_layer.draw_texture_rect(_field, Rect2(Vector2.ZERO, covered), false, _field_tint)


func _draw_marks() -> void:
	if _view.has_area():
		var frame: Rect2 = Rect2(to_map(_view.position), to_map(_view.size)).intersection(Rect2(Vector2.ZERO, picture.size))
		marks_layer.draw_rect(frame, VIEW_COLOR, false, 1.0)
	for threat: Dictionary in _threats:
		var at: Vector2 = to_map(threat["at"])
		marks_layer.draw_circle(at, THREAT_RADIUS + 1.0, Color(0.0, 0.0, 0.0, 0.8))
		marks_layer.draw_circle(at, THREAT_RADIUS, threat["color"])
	for front: Vector2 in _fronts:
		var tip: Vector2 = to_map(front)
		var inward: Vector2 = tip.direction_to(picture.size * 0.5)
		tip += inward * FRONT_SIZE
		var side: Vector2 = inward.orthogonal() * FRONT_SIZE * 0.6
		var head: PackedVector2Array = [tip, tip - inward * FRONT_SIZE + side, tip - inward * FRONT_SIZE - side]
		marks_layer.draw_colored_polygon(head, get_theme_color(&"danger", &"UiTokens"))
		head.append(tip)
		marks_layer.draw_polyline(head, Color(0.0, 0.0, 0.0, 0.8), 1.0)


func _on_picture_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click != null and click.button_index == MOUSE_BUTTON_LEFT:
		_dragging = click.pressed
		if click.pressed:
			navigate_requested.emit(to_world(click.position))
		picture.accept_event()
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null and _dragging:
		navigate_requested.emit(to_world(motion.position))
		picture.accept_event()
