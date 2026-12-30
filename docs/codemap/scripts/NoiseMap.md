# NoiseMap

`game/noise_map.gd` · extends `RefCounted`

Noise (user, 2026-12-17; DESIGN.md "Stream, surges and noise"): what the player does makes noise (breaking rock and mining loud, shots quiet, construction). Noise spreads out over a coarse grid and fades, so a busy base sends a cloud out into the land. Stone dampens it: it moves between two cells as freely as the more closed of them is open, so it runs along the tunnels and caverns and barely seeps through solid rock. Nests it reaches stream harder, dens it reaches grow restless (NestDirector.listen, DenDirector.listen). Pure data (no nodes), so it can be unit tested.

## Properties

- `cell: float = 16.0`: Cell size in world pixels (each side).
- `half_life: float = 90.0`: Seconds (game time) for noise to fade to half.
- `spread: float = 2.0`: How fast noise spreads: the share of a cell's noise that moves out to its four neighbours per second. Spread reach grows with sqrt(spread × time), so this sets how far a cloud gets before it fades.
- `rock_carry: float = 0.05`: How much noise still moves between cells that are solid rock (0..1 of what open ground carries). Above zero, so a sealed pocket still hears a little of a fight next door.

## Constants

- `SAMPLE: int = 4`: Openness samples the solid mask every this many px each way.

## Methods

- `_init(world_size: int = 512, cell_px: float = 16.0, fade_half_life: float = 90.0, spread_rate: float = 2.0) -> void`
- `size() -> int`: Cells per side.
- `add(at: Vector2, amount: float) -> void`: Adds *amount* of noise at *at* (a world position).
- `noise_at(at: Vector2) -> float`: The noise in the cell holding *at* (a world position); 0 off the map.
- `step(seconds: float) -> void`: Lets *seconds* of game time pass: noise spreads to the neighbouring cells and fades. Spreading runs in steps that move at most half a cell's noise each (every cell keeps at least half its own, so it stays smooth and stable) however long the call is. Nothing leaves over the map's edge.
- `update_openness(masks: WorldMasks, rows: int) -> void`: Samples *rows* cell rows of *masks* (WorldMasks.SOLID, every `SAMPLE` px, so a 7 px tunnel is still seen), carrying on where the last call stopped: the whole grid takes size() / rows calls, which keeps each call cheap. Then works out how freely noise moves between the cells it touched and their neighbours.
- `set_openness(open: PackedFloat32Array) -> void`: Sets every cell's open share at once (*open* has size() × size() values, 0..1), for unit tests.
- `openness_at(at: Vector2) -> float`: How open the cell at *at* is (0 solid rock .. 1 open ground).
- `clear() -> void`
- `level_at(at: Vector2) -> float`: Noise in the cell at *at*.
- `total() -> float`: All the noise on the map (spreading keeps it; only fading lowers it).
- `to_image(full: float, colors: Gradient) -> Image`: The grid as an image for the overlay: one pixel per cell, colored along *colors* and reaching its last color at *full* noise (a square root, so faint noise far out still shows). Silent cells get the first color.

## Private methods

`_spread_once`, `_update_carry`, `_carry`, `_cell_of`, `_index`

## Uses

[WorldMasks](WorldMasks.md)

## Used by

[DenDirector](DenDirector.md), [Main](Main.md), [NestDirector](NestDirector.md), [NoiseLayer](NoiseLayer.md)

## Tested by

[test_noise](test_noise.md), [test_overlays](test_overlays.md)
