extends Node2D
## Unit scale sheet: every size in the game drawn at true scale on one canvas, so designs can be
## talked through in world pixels (1 unit = 1 world pixel = 1 map cell). Reads building numbers
## from BuildingCatalog, the network numbers from Buildings' defaults, and the world numbers
## (core, hollow, sight, map size) from the main scene's GpuWorld, so it stays in sync.
## Pan with the pan actions (WASD / arrows), zoom with the wheel.

## Main scene whose GpuWorld settings are shown.
@export var main_scene: PackedScene = preload("res://game/main.tscn")
@export var pan_speed: float = 300.0
@export var zoom_step: float = 1.15
## Gap between the building columns in row 1, in world pixels.
@export var column_gap: float = 80.0

## Enemy body sizes in pixels (SIZE in agents.glsl; not in a GDScript catalog yet).
const ENEMY_SIZES: Array[int] = [1, 2, 3, 2]
const GRID_COLOR: Color = Color(1.0, 1.0, 1.0, 0.04)
const GRID_MAJOR_COLOR: Color = Color(1.0, 1.0, 1.0, 0.12)
const SIGHT_COLOR: Color = Color(0.8, 0.85, 1.0, 0.45)
const TEXT_COLOR: Color = Color(0.9, 0.9, 0.9)
const NOTE_COLOR: Color = Color(0.65, 0.65, 0.65)
const BODY_SIZE: float = BuildingLayout.BODY
const FONT_SIZE: int = 13

# Rows, top to bottom (world y).
const BUILDINGS_Y: float = 0.0
const CORE_Y: float = 200.0
const MAP_Y: float = 480.0

@onready var _camera: Camera2D = $Camera
@onready var _labels: Control = $Overlay/Labels
@onready var _help: Label = $Overlay/Help

# World settings read from the main scene.
var _world: Dictionary = {}
var _buildings: Buildings
var _fill_step: float = 5.0
# Text to draw on the overlay: world position, text, color.
var _texts: Array[Dictionary] = []


func _ready() -> void:
	_world = _read_world_settings()
	_buildings = Buildings.new() # Only for its exported defaults (link range, spacing).
	var controller: BuildController = BuildController.new()
	_fill_step = controller.fill_step
	controller.free()
	_labels.draw.connect(_draw_labels)
	_help.text = "Unit scale  ·  1 unit = 1 world pixel = 1 map cell  ·  grid: 8 px, bright every 32 px  ·  pan: WASD / arrows  ·  zoom: wheel"
	_camera.position = Vector2(column_gap * 3.0, 60.0)
	_camera.zoom = Vector2.ONE * 2.0


func _exit_tree() -> void:
	_buildings.free()


func _process(delta: float) -> void:
	var pan: Vector2 = Input.get_vector("pan_left", "pan_right", "pan_up", "pan_down")
	_camera.position += pan * pan_speed * delta / _camera.zoom.x
	_labels.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("zoom_in"):
		_camera.zoom = (_camera.zoom * zoom_step).clampf(0.2, 40.0)
	elif event.is_action_pressed("zoom_out"):
		_camera.zoom = (_camera.zoom / zoom_step).clampf(0.2, 40.0)


# GpuWorld's property values as set in the main scene (SceneState reads a packed scene without
# instancing it, so the GPU world isn't started).
func _read_world_settings() -> Dictionary:
	var values: Dictionary = {}
	var state: SceneState = main_scene.get_state()
	for node: int in state.get_node_count():
		if state.get_node_name(node) != &"GpuWorld":
			continue
		for i: int in state.get_node_property_count(node):
			values[state.get_node_property_name(node, i)] = state.get_node_property_value(node, i)
	return values


func _setting(property: StringName, fallback: Variant) -> Variant:
	return _world.get(property, fallback)


func _draw() -> void:
	_texts.clear()
	_draw_grid(Rect2(-60.0, -80.0, column_gap * 7.0 + 60.0, MAP_Y + 600.0))
	_draw_buildings()
	_draw_enemies(Vector2(column_gap * 7.0 + 10.0, BUILDINGS_Y - 20.0))
	_draw_core_area(Vector2(120.0, CORE_Y + 60.0))
	_draw_fill_examples(Vector2(330.0, CORE_Y))
	_draw_map(Vector2(0.0, MAP_Y))


func _draw_grid(area: Rect2) -> void:
	var x: float = area.position.x
	while x <= area.end.x:
		draw_line(Vector2(x, area.position.y), Vector2(x, area.end.y), GRID_MAJOR_COLOR if int(x) % 32 == 0 else GRID_COLOR, -1.0)
		x += 8.0
	var y: float = area.position.y
	while y <= area.end.y:
		draw_line(Vector2(area.position.x, y), Vector2(area.end.x, y), GRID_MAJOR_COLOR if int(y) % 32 == 0 else GRID_COLOR, -1.0)
		y += 8.0


# Row 1: each building kind with its body, reach (solid) and sight (dashed).
func _draw_buildings() -> void:
	_text(Vector2(-50.0, BUILDINGS_Y - 70.0), "Buildings: body 3×3 px · solid = reach · dashed = sight", TEXT_COLOR)
	for kind: int in BuildingCatalog.NAMES.size():
		var at: Vector2 = Vector2(kind * column_gap, BUILDINGS_Y) + Vector2(0.5, 0.5)
		var color: Color = BuildingCatalog.COLORS[kind]
		var reach: float = BuildingCatalog.RANGES[kind]
		var notes: PackedStringArray = []
		if kind == BuildingCatalog.EXTRACTOR:
			var square: Rect2 = _buildings.extractor_square(at)
			draw_rect(square, Color(color, 0.12))
			draw_rect(square, color, false, -1.0)
			notes.append("square %d×%d" % [square.size.x, square.size.y])
		elif kind == BuildingCatalog.TRANSMITTER:
			draw_arc(at, _buildings.link_range, 0.0, TAU, 96, color, -1.0)
			notes.append("link %d" % _buildings.link_range)
		elif reach > 0.0:
			draw_circle(at, reach, Color(color, 0.1))
			draw_arc(at, reach, 0.0, TAU, 96, color, -1.0)
			notes.append("range %d" % reach)
		_dashed_circle(at, BuildingCatalog.SIGHTS[kind], SIGHT_COLOR)
		notes.append("sight %d" % BuildingCatalog.SIGHTS[kind])
		draw_rect(Rect2(at - Vector2.ONE * BODY_SIZE * 0.5, Vector2.ONE * BODY_SIZE), color)
		_text(at + Vector2(-20.0, 40.0), BuildingCatalog.NAMES[kind], color)
		_text(at + Vector2(-20.0, 46.0), " · ".join(notes), NOTE_COLOR)
	_text(Vector2(-50.0, BUILDINGS_Y + 56.0),
		"High ground: ±20% range per tier (max ±2). Ranges also grow with Range upgrades.", NOTE_COLOR)


# Enemy bodies next to a building body for comparison.
func _draw_enemies(origin: Vector2) -> void:
	_text(origin + Vector2(0.0, -8.0), "Enemies (body px)", TEXT_COLOR)
	draw_rect(Rect2(origin, Vector2.ONE * BODY_SIZE), BuildingCatalog.COLORS[BuildingCatalog.GUN])
	_text(origin + Vector2(6.0, 2.0), "gun body 3", NOTE_COLOR)
	for kind: int in EnemyCatalog.NAMES.size():
		var at: Vector2 = origin + Vector2(0.0, 8.0 + kind * 7.0)
		var size: float = ENEMY_SIZES[kind]
		draw_rect(Rect2(at, Vector2.ONE * size), EnemyCatalog.COLORS[kind])
		_text(at + Vector2(6.0, 1.0), "%s %d" % [EnemyCatalog.NAMES[kind], ENEMY_SIZES[kind]], EnemyCatalog.COLORS[kind])


# The core with its hollow, collect circle, sight, a link circle, a tunnel and the default view.
func _draw_core_area(center: Vector2) -> void:
	var core_radius: float = _setting(&"core_radius", 4.0)
	var hollow: float = _setting(&"clear_radius", 32.0)
	var collect: float = _setting(&"collect_radius", 16.0)
	var sight: float = _setting(&"core_sight", 44.0)
	var terrain: TerrainSettings = _setting(&"terrain", null) as TerrainSettings
	var tunnel: float = terrain.tunnel_width if terrain != null else 8.0
	_text(center + Vector2(-110.0, -110.0), "Core and its hollow", TEXT_COLOR)
	# Default view: main.gd frames about three hollow radii tall at 80% of the screen height.
	var view_height: float = hollow * 3.0 / 0.8
	var aspect: float = get_viewport_rect().size.aspect()
	var view: Rect2 = Rect2(center - Vector2(view_height * aspect, view_height) * 0.5, Vector2(view_height * aspect, view_height))
	draw_rect(view, Color(1.0, 1.0, 1.0, 0.5), false, -1.0)
	_text(view.position + Vector2(2.0, -2.0), "default view %d×%d" % [view.size.x, view.size.y], NOTE_COLOR)
	draw_circle(center, hollow, Color(0.25, 0.2, 0.15, 0.5))
	draw_rect(Rect2(center + Vector2(hollow - 2.0, -tunnel * 0.5), Vector2(40.0, tunnel)), Color(0.25, 0.2, 0.15, 0.5))
	_text(center + Vector2(hollow + 4.0, -tunnel * 0.5 - 2.0), "tunnel %d wide" % tunnel, NOTE_COLOR)
	draw_arc(center, collect, 0.0, TAU, 96, Color(0.4, 0.6, 0.7), -1.0)
	_dashed_circle(center, sight, SIGHT_COLOR)
	draw_arc(center, _buildings.link_range, 0.0, TAU, 96, Color(BuildingCatalog.COLORS[BuildingCatalog.TRANSMITTER], 0.6), -1.0)
	draw_circle(center, core_radius, Color(0.3, 0.9, 1.0))
	_text(center + Vector2(-hollow, hollow + 6.0), "hollow r %d · collect r %d · link r %d · sight r %d · core r %d" % [hollow, collect, _buildings.link_range, sight, core_radius], NOTE_COLOR)


# Building spacing: the closest two buildings may stand, and the default fill step.
func _draw_fill_examples(origin: Vector2) -> void:
	var fill_step: float = maxf(_fill_step, _buildings.spacing)
	_text(origin + Vector2(0.0, -8.0), "Spacing (centers): minimum %d · fill drag %d" % [_buildings.spacing, fill_step], TEXT_COLOR)
	for i: int in 6:
		_body(origin + Vector2(i * _buildings.spacing, 4.0), BuildingCatalog.GUN)
		_body(origin + Vector2(i * fill_step, 14.0), BuildingCatalog.GUN)
	_text(origin + Vector2(34.0, 4.0), "every %d px" % _buildings.spacing, NOTE_COLOR)
	_text(origin + Vector2(34.0, 14.0), "every %d px" % fill_step, NOTE_COLOR)
	var tile: Rect2 = _buildings.extractor_square(Vector2.ZERO)
	for i: int in 3:
		var at: Vector2 = origin + Vector2(10.0 + i * tile.size.x, 50.0)
		draw_rect(_buildings.extractor_square(at), Color(BuildingCatalog.COLORS[BuildingCatalog.EXTRACTOR], 0.6), false, -1.0)
		_body(at, BuildingCatalog.EXTRACTOR)
	_text(origin + Vector2(0.0, 26.0), "extractors filled: squares tile every %d px" % tile.size.x, NOTE_COLOR)


# The whole map at scale, with the default view and the hollow inside it.
func _draw_map(origin: Vector2) -> void:
	var size: float = _setting(&"world_size", 512)
	var hollow: float = _setting(&"clear_radius", 32.0)
	var center: Vector2 = origin + Vector2(size, size) * 0.5
	_text(origin + Vector2(0.0, -8.0), "Whole map %d×%d (scroll down)" % [size, size], TEXT_COLOR)
	draw_rect(Rect2(origin, Vector2(size, size)), Color(1.0, 1.0, 1.0, 0.5), false, -1.0)
	var terrain: TerrainSettings = _setting(&"terrain", null) as TerrainSettings
	if terrain != null and terrain.cocoon_size > 0.0:
		draw_arc(center, size * 0.5 * terrain.cocoon_size, 0.0, TAU, 128, Color(0.5, 0.5, 0.55), -1.0)
		_text(center + Vector2(-40.0, -size * 0.5 * terrain.cocoon_size - 4.0), "cocoon edge (approx.)", NOTE_COLOR)
	draw_circle(center, hollow, Color(0.25, 0.2, 0.15, 0.6))
	var view_height: float = hollow * 3.0 / 0.8
	var aspect: float = get_viewport_rect().size.aspect()
	draw_rect(Rect2(center - Vector2(view_height * aspect, view_height) * 0.5, Vector2(view_height * aspect, view_height)), Color(1.0, 1.0, 1.0, 0.5), false, -1.0)
	_text(center + Vector2(-40.0, view_height * 0.5 + 8.0), "default view", NOTE_COLOR)


func _body(at: Vector2, kind: int) -> void:
	draw_rect(Rect2(at - Vector2.ONE * BODY_SIZE * 0.5, Vector2.ONE * BODY_SIZE), BuildingCatalog.COLORS[kind])


func _dashed_circle(center: Vector2, radius: float, color: Color) -> void:
	var segments: int = 48
	for i: int in segments:
		if i % 2 == 0:
			draw_arc(center, radius, TAU * i / segments, TAU * (i + 1) / segments, 4, color, -1.0)


# Queues text for the overlay (drawn in screen space so it stays sharp at any zoom).
func _text(at: Vector2, text: String, color: Color) -> void:
	_texts.append({"at": at, "text": text, "color": color})


func _draw_labels() -> void:
	var font: Font = ThemeDB.fallback_font
	var to_screen: Transform2D = get_canvas_transform()
	for entry: Dictionary in _texts:
		_labels.draw_string(font, to_screen * (entry["at"] as Vector2), entry["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, entry["color"])
