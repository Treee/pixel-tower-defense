extends Node2D
## Performance prototype: wires the GPU world, camera, brush painting and the stats overlay.

const BRUSHES: Array[int] = [
	PixelMaterial.FIRE, PixelMaterial.OIL, PixelMaterial.WATER, PixelMaterial.POISON,
	PixelMaterial.EXPLOSIVE, PixelMaterial.STONE, PixelMaterial.EMPTY,
]

## Spiral kinds in GpuWorld.spiral_kind order.
const SPIRAL_KIND_NAMES: Array[String] = ["all Riveters", "all Drills", "all Charges", "all Emitters"]

@export var pan_speed: float = 900.0
@export var zoom_step: float = 1.15
@export var min_zoom: float = 0.1
@export var max_zoom: float = 16.0
## Vsync off so the max-FPS slider decides the frame rate (vsync would cap it at the monitor rate).
@export var disable_vsync: bool = true
@export var start_turrets: int = 1000

var _brush_index: int = 0
var _brush_radius: int = 8

@onready var gpu_world: GpuWorld = $GpuWorld
@onready var world_sprite: Sprite2D = $WorldSprite
@onready var camera: Camera2D = $Camera
@onready var overlay: DebugOverlay = $DebugOverlay


func _ready() -> void:
	if disable_vsync:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	world_sprite.texture = gpu_world.texture
	var world_extent: Vector2 = Vector2(gpu_world.world_size, gpu_world.world_size)
	camera.position = world_extent * 0.5
	var fit: float = get_viewport_rect().size.y / world_extent.y * 0.95
	camera.zoom = Vector2.ONE * fit
	gpu_world.gpu_time_measured.connect(overlay.set_gpu_ms)
	overlay.max_fps_changed.connect(_on_max_fps_changed)
	_on_max_fps_changed(overlay.max_fps())
	gpu_world.turret_count = start_turrets
	_refresh_overlay()


func _process(delta: float) -> void:
	var pan: Vector2 = Input.get_vector("pan_left", "pan_right", "pan_up", "pan_down")
	camera.position += pan * pan_speed * delta / camera.zoom.x
	if get_viewport().gui_get_hovered_control() != null:
		return # Don't paint through the overlay (e.g. while dragging the FPS slider).
	var cell: Vector2i = Vector2i(get_global_mouse_position().floor())
	if Input.is_action_pressed("paint"):
		gpu_world.paint(cell, _brush_radius, BRUSHES[_brush_index])
	elif Input.is_action_pressed("paint_wall"):
		gpu_world.paint(cell, maxi(_brush_radius / 3, 1), PixelMaterial.WALL)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("zoom_in"):
		_zoom_by(zoom_step)
	elif event.is_action_pressed("zoom_out"):
		_zoom_by(1.0 / zoom_step)
	elif event.is_action_pressed("brush_next"):
		_brush_index = (_brush_index + 1) % BRUSHES.size()
	elif event.is_action_pressed("brush_prev"):
		_brush_index = (_brush_index - 1 + BRUSHES.size()) % BRUSHES.size()
	elif event.is_action_pressed("brush_bigger"):
		_brush_radius = mini(_brush_radius + 2, 64)
	elif event.is_action_pressed("brush_smaller"):
		_brush_radius = maxi(_brush_radius - 2, 1)
	elif event.is_action_pressed("agents_more"):
		gpu_world.agent_count = maxi(gpu_world.agent_count * 2, 1000)
	elif event.is_action_pressed("agents_less"):
		gpu_world.agent_count = gpu_world.agent_count / 2
	elif event.is_action_pressed("turrets_more"):
		gpu_world.turret_count = maxi(gpu_world.turret_count * 2, 100)
	elif event.is_action_pressed("turrets_less"):
		gpu_world.turret_count = gpu_world.turret_count / 2
	elif event.is_action_pressed("toggle_flow"):
		gpu_world.show_flow = not gpu_world.show_flow
	elif event.is_action_pressed("regenerate"):
		gpu_world.regenerate(randi())
	elif event.is_action_pressed("toggle_bullets"):
		gpu_world.bullets = not gpu_world.bullets
	elif event.is_action_pressed("spiral_kind_next"):
		# Mixed, then one kind at a time (Riveters alone are the bullets' worst case).
		gpu_world.spiral_kind = (gpu_world.spiral_kind + 2) % 5 - 1
	else:
		return
	_refresh_overlay()


func _zoom_by(factor: float) -> void:
	camera.zoom = (camera.zoom * factor).clampf(min_zoom, max_zoom)


func _on_max_fps_changed(fps: int) -> void:
	Engine.max_fps = fps


func _refresh_overlay() -> void:
	overlay.set_info(gpu_world.agent_count, gpu_world.turret_count, gpu_world.world_size,
		PixelMaterial.NAMES[BRUSHES[_brush_index]], _brush_radius)
	var kind_name: String = "mixed" if gpu_world.spiral_kind < 0 else SPIRAL_KIND_NAMES[gpu_world.spiral_kind]
	overlay.set_extra("Guns fire %s (P) · turrets %s (K)" % [
		"bullets" if gpu_world.bullets else "instant hits", kind_name])
