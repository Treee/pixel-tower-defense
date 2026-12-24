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

var _world_size: float = 1.0
var _view: Rect2 = Rect2()
var _threats: Array[Dictionary] = [] # {at, color}
var _dragging: bool = false
var _field: Texture2D
var _field_cell: float = 1.0
var _field_tint: Color = Color.WHITE

@onready var picture: TextureRect = %Picture


func _ready() -> void:
	picture.gui_input.connect(_on_picture_input)
	# Drawing on the picture from here: its draw signal lets this script paint over it.
	picture.draw.connect(_draw_marks)


## Hands down the world's texture and size (world pixels on a side).
func setup(texture: Texture2D, world_size: int) -> void:
	picture.texture = texture
	_world_size = maxf(world_size, 1.0)


## The camera's view, in world pixels.
func show_view(view: Rect2) -> void:
	if view != _view:
		_view = view
		picture.queue_redraw()


## Threat alerts (AlertBoard.Alert with arrow set and a position) as dots.
func show_threats(alerts: Array[AlertBoard.Alert]) -> void:
	_threats.clear()
	for alert: AlertBoard.Alert in alerts:
		if alert.arrow and not alert.entries.is_empty() and alert.entries[0].has("at"):
			_threats.append({"at": alert.entries[0]["at"],
				"color": get_theme_color(AlertStrip.SEVERITY_TOKENS[alert.severity], &"UiTokens")})
	picture.queue_redraw()


## The active overlay's field picture (null for none): [param cell] world pixels a texel, from
## the world's top left, drawn with [param tint]. Updates to the texture show by themselves.
func show_field(texture: Texture2D, cell: float, tint: Color) -> void:
	_field = texture
	_field_cell = cell
	_field_tint = tint
	picture.queue_redraw()


## World position -> the picture's pixels, and back.
func to_map(world: Vector2) -> Vector2:
	return world / _world_size * picture.size


func to_world(map: Vector2) -> Vector2:
	return (map / picture.size * _world_size).clamp(Vector2.ZERO, Vector2.ONE * _world_size)


func _draw_marks() -> void:
	if _field != null:
		var covered: Vector2 = to_map(Vector2(_field.get_size()) * _field_cell)
		picture.draw_texture_rect(_field, Rect2(Vector2.ZERO, covered), false, _field_tint)
	if _view.has_area():
		var frame: Rect2 = Rect2(to_map(_view.position), to_map(_view.size)).intersection(Rect2(Vector2.ZERO, picture.size))
		picture.draw_rect(frame, VIEW_COLOR, false, 1.0)
	for threat: Dictionary in _threats:
		var at: Vector2 = to_map(threat["at"])
		picture.draw_circle(at, THREAT_RADIUS + 1.0, Color(0.0, 0.0, 0.0, 0.8))
		picture.draw_circle(at, THREAT_RADIUS, threat["color"])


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
