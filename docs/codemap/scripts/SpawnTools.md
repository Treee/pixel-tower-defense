# SpawnTools

`game/ui/spawn_tools.gd` · extends `ScrollContainer`

The debug panel's Spawns tab: sandbox mode (no automatic waves) and a spawn controller that builds one enemy variant (kind, level, size, element, affixes) and spawns a group of it at the wave's spawn sites, the map edges, where the player clicks or at every spawn point the player placed, once or again every few seconds. Only signals; main spawns.

## Signals

- `sandbox_changed(on: bool)`: Sandbox mode switched.
- `spawn_requested(variant: EnemyVariant, level: int, where: int)`: Spawn *variant* (its count included) at wave level *level*'s toughness, *where* being one of WHERE's indices (not "where I click": see click_spawn_changed; WHERE_POINTS = the whole group at each spawn point).
- `horde_spawn_requested(variant: EnemyVariant, level: int, where: int)`: Spawn *variant* (its count included) as pixel horde stacks at wave level *level*'s toughness (the "Pixel horde" box with a kind the horde holds), *where* as in spawn_requested.
- `click_spawn_changed(on: bool)`: Click-to-spawn switched on or off: while on, each click on the map spawns the group there.
- `points_tool_changed(on: bool)`: Placing spawn points switched on or off (the "Place points" toggle, off by default): while on, a left click on the map adds a point and a right click removes the nearest.
- `clear_points_requested`
- `kill_all_requested`
- `stream_changed(on: bool)`: Stream mode switched (feel test: no breaks, enemies all the time, surges).
- `surge_requested`: Start a surge now (stream mode).

## Properties

- `hp_scale_for: Callable`: How tough a level's enemies are (WaveDirector.plan_for(level).hp_scale); main sets it.

## Constants

- `WHERE: Array[Array]`: Where spawns appear: [label, GpuWorld.SpawnMode].

Also: `WHERE_CLICK: int = 2`, `WHERE_POINTS: int = 3`, `ELEMENT_NAMES: Array[String] = ["None", "Fire", "Frost", "Electric", "Acid"]`

## Methods

- `as_horde() -> bool`: True when the group goes out as pixel horde stacks (the box ticked, and a Swarm the horde can hold: 1 px, plain or an element, no affixes).
- `variant() -> EnemyVariant`: The group as set up now.
- `static spawn_mode(where: int) -> GpuWorld.SpawnMode`: The spawn *where* stands for (a GpuWorld.SpawnMode).
- `static make_variant(kind: int, level: int, size: int, element: int, affixes: int, count: int) -> EnemyVariant`: An enemy variant from the controller's choices; the body is never smaller than its kind's.
- `show_sandbox(on: bool) -> void`: Shows sandbox mode as main has it, without emitting.
- `show_stream(on: bool) -> void`: Shows stream mode as main has it, without emitting.
- `show_point_count(count: int) -> void`: Shows how many spawn points there are, without emitting.
- `stop_tools() -> void`: Switches the map-click tools off when the panel closes: click-to-spawn goes back to the wave sites; spawn points stay (a repeat keeps spawning there) but "Place points" goes off, so clicks build again.

## Private methods

`_ready`, `_on_spawn_pressed`, `_on_stream_toggled`, `_on_repeat_toggled`, `_on_kind_selected`, `_on_where_selected`, `_update_spawn_button`, `_refresh`

## In scenes and resources

- `game/ui/spawn_tools.tscn` node `.` (ScrollContainer)

## Uses

[EnemyCatalog](EnemyCatalog.md), [EnemyVariant](EnemyVariant.md), [GpuWorld](GpuWorld.md)

## Used by

[DebugPanel](DebugPanel.md), [Main](Main.md)

## Tested by

[test_sandbox_tools](test_sandbox_tools.md)
