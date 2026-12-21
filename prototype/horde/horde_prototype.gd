extends Node2D
## Billion horde prototype: wires the horde field, camera, tools and the stats panel.
## Hold left mouse: burn at the cursor. Right mouse: paint wall. 0: place a flamethrower.
## X / Delete: remove a flamethrower and walls under the cursor. = / -: spawn rate x2 / /2.
## [ / ]: brush size. F: creatures / density heat map. R: new map.

@export var pan_speed: float = 600.0
@export var zoom_step: float = 1.15
@export var min_zoom: float = 0.25
@export var max_zoom: float = 24.0

var _brush_radius: float = 8.0
var _kills: float = 0.0
var _core_hits: float = 0.0
var _spawned: float = 0.0
var _alive: float = 0.0
var _walls_lost: int = 0
var _gpu_ms: float = 0.0
## Kills over the last second, one entry per tick.
var _recent_kills: Array[float] = []

@onready var field: HordeField = $HordeField
@onready var field_sprite: Sprite2D = $FieldSprite
@onready var markers: HordeMarkers = $Markers
@onready var camera: Camera2D = $Camera
@onready var stats_label: Label = %StatsLabel


func _ready() -> void:
	field_sprite.texture = field.texture
	field_sprite.scale = Vector2.ONE / field.render_scale
	var extent: Vector2 = Vector2(field.world_size, field.world_size)
	camera.position = extent * 0.5
	camera.zoom = Vector2.ONE * get_viewport_rect().size.y / extent.y * 0.95
	field.tick_read.connect(_on_tick_read)
	field.gpu_time_measured.connect(func(ms: float) -> void: _gpu_ms = ms)
	field.flamers_read.connect(func(_f: PackedVector4Array) -> void: _refresh_markers())
	markers.flamer_hp = field.flamer_hp
	_refresh_markers()


func _process(delta: float) -> void:
	var pan: Vector2 = Input.get_vector("pan_left", "pan_right", "pan_up", "pan_down")
	camera.position += pan * pan_speed * delta / camera.zoom.x
	var cursor: Vector2 = get_global_mouse_position()
	var over_ui: bool = get_viewport().gui_get_hovered_control() != null
	field.hand_pos = cursor
	field.hand_radius = _brush_radius
	field.hand_on = Input.is_action_pressed("paint") and not over_ui
	if Input.is_action_pressed("paint_wall") and not over_ui:
		field.paint_wall(cursor, maxf(_brush_radius * 0.4, 1.0))
	markers.brush_at = cursor
	markers.brush_radius = _brush_radius
	markers.queue_redraw()
	_refresh_stats()


func _unhandled_input(event: InputEvent) -> void:
	var cursor: Vector2 = get_global_mouse_position()
	if event.is_action_pressed("zoom_in"):
		_zoom_by(zoom_step)
	elif event.is_action_pressed("zoom_out"):
		_zoom_by(1.0 / zoom_step)
	elif event.is_action_pressed("quickbar_10"): # Key 0.
		field.add_flamer(cursor.round())
		_refresh_markers()
	elif event.is_action_pressed("sell"):
		field.remove_flamer_near(cursor, 4.0)
		field.erase_walls(cursor, _brush_radius)
		_refresh_markers()
	elif event.is_action_pressed("agents_more"):
		field.spawn_rate *= 2.0
	elif event.is_action_pressed("agents_less"):
		field.spawn_rate *= 0.5
	elif event.is_action_pressed("brush_bigger"):
		_brush_radius = minf(_brush_radius + 2.0, 40.0)
	elif event.is_action_pressed("brush_smaller"):
		_brush_radius = maxf(_brush_radius - 2.0, 2.0)
	elif event.is_action_pressed("toggle_flow"):
		field.view_mode = 1 - field.view_mode
	elif event.is_action_pressed("regenerate"):
		field.regenerate(randi() % 1000000)
		_kills = 0.0
		_core_hits = 0.0
		_spawned = 0.0
		_walls_lost = 0
		_refresh_markers()


func _zoom_by(factor: float) -> void:
	camera.zoom = (camera.zoom * factor).clampf(min_zoom, max_zoom)


func _on_tick_read(kills: float, core_hits: float, alive: float, spawned: float, walls_lost: int) -> void:
	_kills += kills
	_core_hits += core_hits
	_spawned += spawned
	_alive = alive
	_walls_lost += walls_lost
	_recent_kills.append(kills)
	if _recent_kills.size() > Engine.physics_ticks_per_second:
		_recent_kills.pop_front()


func _refresh_markers() -> void:
	markers.flamers = field.flamers()
	markers.sources = field.source_points
	markers.queue_redraw()


func _refresh_stats() -> void:
	var kills_per_second: float = 0.0
	for k: float in _recent_kills:
		kills_per_second += k
	stats_label.text = "\n".join([
		"Spawned  %s" % _big(_spawned),
		"Alive    %s" % _big(_alive),
		"Killed   %s  (%s/s)" % [_big(_kills), _big(kills_per_second)],
		"Reached core  %s" % _big(_core_hits),
		"Wall px lost  %d" % _walls_lost,
		"Spawn rate  %s/tick (base %s)" % [_big(field.current_spawn_rate()), _big(field.spawn_rate)],
		"Map %d²  GPU %.2f ms/tick  FPS %d" % [field.world_size, _gpu_ms, Engine.get_frames_per_second()],
		"LMB burn · RMB wall · 0 flamer · X remove",
		"= - rate · [ ] brush · F heat map · R new map",
	])


static func _big(value: float) -> String:
	if value >= 1.0e9:
		return "%.2fB" % (value / 1.0e9)
	if value >= 1.0e6:
		return "%.2fM" % (value / 1.0e6)
	if value >= 1.0e4:
		return "%.1fk" % (value / 1.0e3)
	return "%d" % roundi(value)
