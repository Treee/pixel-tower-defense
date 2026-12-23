# SpawnPoints

`game/tools/spawn_points.gd` · extends `Node2D`

Debug sandbox: spots on the map where the spawn controller sends its group ("Where: Spawn points" in the debug panel's Spawns tab). Main adds and removes them from map clicks; drawn as numbered rings over the world until cleared.

## Signals

- `changed(count: int)`: The points changed (added, removed, cleared).

## Properties

- `@export pick_radius: float = 10.0`: How close a right click must be to a point to remove it (world pixels).
- `@export color: Color = Color(1.0, 0.35, 0.25)`
- `points: PackedVector2Array = PackedVector2Array()`

## Methods

- `add(at: Vector2) -> void`: Adds a point at *at* (world position).
- `remove_near(at: Vector2) -> bool`: Removes the point nearest *at* within `pick_radius`; returns whether one went.
- `clear() -> void`

## Private methods

`_changed`, `_draw`

## In scenes and resources

- `game/main.tscn` node `SpawnPoints` (Node2D)

## Used by

[Main](Main.md)
