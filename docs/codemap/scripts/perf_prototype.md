# perf_prototype

`prototype/perf/perf_prototype.gd` · extends `Node2D`

Performance prototype: wires the GPU world, camera, brush painting and the stats overlay.

## Properties

- `@export pan_speed: float = 900.0`
- `@export zoom_step: float = 1.15`
- `@export min_zoom: float = 0.1`
- `@export max_zoom: float = 16.0`
- `@export disable_vsync: bool = true`: Vsync off so the max-FPS slider decides the frame rate (vsync would cap it at the monitor rate).
- `@export start_turrets: int = 1000`
- `@onready gpu_world: GpuWorld = $GpuWorld`
- `@onready world_sprite: Sprite2D = $WorldSprite`
- `@onready camera: Camera2D = $Camera`
- `@onready overlay: DebugOverlay = $DebugOverlay`

## Constants

- `SPIRAL_KIND_NAMES: Array[String]`: Spiral kinds in GpuWorld.spiral_kind order.

Also: `BRUSHES: Array[int]`

## Private methods

`_ready`, `_process`, `_unhandled_input`, `_zoom_by`, `_on_max_fps_changed`, `_refresh_overlay`

## In scenes and resources

- `prototype/perf/perf_prototype.tscn` node `.` (Node2D)

## Uses

[DebugOverlay](DebugOverlay.md), [GpuWorld](GpuWorld.md), [PixelMaterial](PixelMaterial.md)
