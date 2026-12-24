# ActivityMap

`game/activity_map.gd` · extends `RefCounted`

Where the fighting is (user, 2026-12-15): a coarse heat grid over the world. The damage enemies take adds heat where they stand when hit (Main feeds it from GpuWorld.enemies_hit); heat fades with a half-life, so the map shows where the action is now and where it moved away from. The bot puts its fronts on the hot spots and its economy where it is cold. Pure data (no nodes), so it can be unit tested.

## Properties

- `cell: float = 16.0`: Cell size in world pixels (each side).
- `half_life: float = 60.0`: Seconds (game time) for heat to fade to half.

## Methods

- `_init(world_size: int = 512, cell_px: float = 16.0, fade_half_life: float = 60.0) -> void`
- `add(at: Vector2, amount: float) -> void`: Adds *amount* of heat at *at* (a world position).
- `fade(seconds: float) -> void`: Lets *seconds* of game time pass: every cell fades by the half-life.
- `clear() -> void`
- `heat_at(at: Vector2) -> float`: Heat in the cell at *at*.
- `heat_near(at: Vector2, radius: float) -> float`: Heat summed over the cells within *radius* of *at* (whole cells by their centers).
- `warm_cells(min_heat: float) -> Dictionary[Rect2, float]`: Every cell with at least *min_heat*: its world rectangle -> its heat (for drawing).
- `size() -> int`: Cells on a side.
- `values() -> PackedFloat32Array`: Every cell's heat, row by row from the top left (a copy).
- `max_heat() -> float`
- `hot_spots(count: int, min_heat: float, share: float, spacing: float) -> Array[Vector2]`: The hottest places, at most *count*, each at least *spacing* px from the others, with heat of at least *min_heat* and *share* of the hottest cell's. Each is the heat-weighted middle of its cell and the eight round it, hottest first.

## Private methods

`_middle`, `_cell_of`, `_center_of`, `_index`

## Used by

[BotPlayer](BotPlayer.md), [FightingLayer](FightingLayer.md), [Main](Main.md)

## Tested by

[test_activity_map](test_activity_map.md), [test_bot](test_bot.md), [test_overlays](test_overlays.md)
