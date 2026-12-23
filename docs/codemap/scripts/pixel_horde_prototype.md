# pixel_horde_prototype

`prototype/pixel_horde/pixel_horde_prototype.gd` · extends `Node2D`

Pixel horde prototype: wires the field, camera, tools and the stats panel. Hold left mouse: burn at the cursor. Right mouse: paint wall. 0: place a flamethrower. X / Delete: remove a flamethrower and walls under the cursor. = / -: spawn rate x2 / /2. [ / ]: brush size. F: stack height heat map. R: new map.

## Properties

- `@export pan_speed: float = 600.0`
- `@export zoom_step: float = 1.15`
- `@export min_zoom: float = 0.25`
- `@export max_zoom: float = 32.0`
- `@onready field: PixelHordeField = $PixelHordeField`
- `@onready field_sprite: Sprite2D = $FieldSprite`
- `@onready markers: HordeMarkers = $Markers`
- `@onready camera: Camera2D = $Camera`
- `@onready stats_label: Label = %StatsLabel`

## Private methods

`_ready`, `_process`, `_unhandled_input`, `_zoom_by`, `_on_tick_read`, `_refresh_markers`, `_refresh_stats`, `_big`

## In scenes and resources

- `prototype/pixel_horde/pixel_horde_prototype.tscn` node `.` (Node2D)

## Uses

[HordeMarkers](HordeMarkers.md), [PixelHordeField](PixelHordeField.md)
