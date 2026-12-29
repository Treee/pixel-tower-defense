# ScaleBase

`game/tools/scale_base.gd` · extends `Node2D`

A packed base of `building_count` buildings to look at by hand (issue #13; run it with F6): the real game on a blank 2048² map, without waves. Once it stands, a turret in view is wrecked every `wreck_every` seconds with no rubble to rebuild it, and the label says how long the alert took to show. Then the rubble arrives and it is rebuilt. The numbers version, with fights: test/scenarios/bench_scale_scenarios.gd.

## Properties

- `@export building_count: int = 100000`
- `@export world_size: int = 2048`
- `@export placed_per_frame: int = 1500`: Buildings placed per frame while the base goes up.
- `@export wreck_every: float = 8.0`: Seconds from a rebuilt turret to the next wreck.
- `@export wreck_stays: float = 8.0`: Seconds a wreck stays before its rubble arrives.
- `@export min_zoom: float = 0.3`: The camera's zoom limit here (main.tscn's stops well before the whole base fits).

## Constants

- `BLANK_TERRAIN: String = "res://test/scenarios/blank_terrain.tres"`: Loaded when the scene runs: exported builds leave the test folder out.
- `STEP: float = 6.0`: Buildings stand on a square grid this far apart (Buildings.spacing).
- `RELAY_EVERY: int = 4`: A transmitter on every RELAY_EVERY-th grid line both ways, a generator every GENERATOR_EVERY-th spot.
- `RUIN_ALERT: StringName = &"problem_0"`: The alert strip's id for wrecked buildings (AlertBoard: one alert per Buildings.Problem).

Also: `MAIN_SCENE: PackedScene = preload("res://game/main.tscn")`, `GENERATOR_EVERY: int = 9`, `TURRETS: Array[int]`

## Private methods

`_ready`, `_run`, `_fill`, `_place`, `_wreck_one`, `_alert_shown`, `_turret_in_view`

## In scenes and resources

- `game/tools/scale_base.tscn` node `.` (Node2D)

## Uses

[AlertBoard](AlertBoard.md), [BuildingCatalog](BuildingCatalog.md), [BuildingLayout](BuildingLayout.md), [Buildings](Buildings.md), [DenDirector](DenDirector.md), [GpuWorld](GpuWorld.md), [Main](Main.md), [MapSetup](MapSetup.md), [ResourceCatalog](ResourceCatalog.md), [TerrainSettings](TerrainSettings.md)
