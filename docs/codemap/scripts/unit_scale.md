# unit_scale

`game/tools/unit_scale.gd` · extends `Node2D`

Unit scale sheet: every size in the game drawn at true scale on one canvas, so designs can be talked through in world pixels (1 unit = 1 world pixel = 1 map cell). Reads building numbers from BuildingCatalog, the network numbers from Buildings' defaults, and the world numbers (core, hollow, sight, map size) from the main scene's GpuWorld, so it stays in sync. Pan with the pan actions (WASD / arrows), zoom with the wheel.

## Properties

- `@export main_scene: PackedScene = preload("res://game/main.tscn")`: Main scene whose GpuWorld settings are shown.
- `@export pan_speed: float = 300.0`
- `@export zoom_step: float = 1.15`
- `@export column_gap: float = 80.0`: Gap between the building columns in row 1, in world pixels.

## Constants

- `ENEMY_SIZES: Array[int] = [1, 2, 3, 2]`: Enemy body sizes in pixels (SIZE in agents.glsl; not in a GDScript catalog yet).

Also: `GRID_COLOR: Color = Color(1.0, 1.0, 1.0, 0.04)`, `GRID_MAJOR_COLOR: Color = Color(1.0, 1.0, 1.0, 0.12)`, `SIGHT_COLOR: Color = Color(0.8, 0.85, 1.0, 0.45)`, `TEXT_COLOR: Color = Color(0.9, 0.9, 0.9)`, `NOTE_COLOR: Color = Color(0.65, 0.65, 0.65)`, `BODY_SIZE: float = BuildingLayout.BODY`, `FONT_SIZE: int = 13`, `BUILDINGS_Y: float = 0.0`, `CORE_Y: float = 200.0`, `MAP_Y: float = 480.0`

## Private methods

`_ready`, `_exit_tree`, `_process`, `_unhandled_input`, `_read_world_settings`, `_setting`, `_draw`, `_draw_grid`, `_draw_buildings`, `_draw_enemies`, `_draw_core_area`, `_draw_fill_examples`, `_draw_map`, `_body`, `_dashed_circle`, `_text`, `_draw_labels`

## In scenes and resources

- `game/tools/unit_scale.tscn` node `.` (Node2D)

## Uses

[BuildController](BuildController.md), [BuildingCatalog](BuildingCatalog.md), [BuildingLayout](BuildingLayout.md), [Buildings](Buildings.md), [EnemyCatalog](EnemyCatalog.md), [Main](Main.md), [TerrainSettings](TerrainSettings.md), [UiPreferences](UiPreferences.md)
