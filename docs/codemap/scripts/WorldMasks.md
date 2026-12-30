# WorldMasks

`game/world_masks.gd` · extends `RefCounted`

The world's masks on the CPU (user, 2026-12-16): one byte per world pixel, each bit the answer to one question about that pixel, worked out on the GPU (shaders/masks.glsl) about once a second and read back (GpuWorld.masks_read). Game logic asks with one byte read instead of scanning pixels. A mask may be a second old: use it to filter candidates, and check the spot finally chosen the exact way where being wrong matters. Main owns one and hands it to whoever checks placement (BuildController, BotPlayer).

## Properties

- `size: int = 0`
- `bytes: PackedByteArray = PackedByteArray()`
- `version: int = 0`: Counts the readbacks taken, so callers can tell a fresh picture from the one they saw.

## Constants

- `BODY_ON_ROCK: int = 1`: A building centered here would stand on rock (stone, ore, walls, bedrock, the core) or partly off the map. Mirrors MASK_BODY_ON_ROCK in masks.glsl.
- `SOLID: int = 2`: The pixel itself is solid (rock, walls, the core): noise is damped here (NoiseMap). Mirrors MASK_SOLID in masks.glsl.
- `BODY_ON_VENT: int = 4`: A building centered here would cover part of a vent. Mirrors MASK_BODY_ON_VENT.
- `VENT: int = 8`: The pixel itself is a vent (no walls on it). Mirrors MASK_VENT.
- `VENT_MIDDLE: int = 16`: The pixel is an open vent's middle, where an extractor stands. Mirrors MASK_VENT_MIDDLE.
- `VENT_EXPLOSIVE: int = 32`: With VENT_MIDDLE: the vent leaks explosive gas (else poison). Mirrors MASK_VENT_EXPLOSIVE.
- `EXPLORED: int = 64`: The pixel was in sight at some point. Mirrors MASK_EXPLORED.
- `BLOCKS_BUILDING: int = BODY_ON_ROCK | BODY_ON_VENT`: Any reason in the ground why a building can't be centered here.

## Methods

- `_init(world_size: int = 0) -> void`
- `update(data: PackedByteArray) -> void`: Takes a readback (size × size bytes).
- `is_ready() -> bool`: Whether there is a picture yet (none in unit tests unless one is made).
- `has(at: Vector2, bit: int) -> bool`: Whether *bit* (or any of several, or-ed together) is set at *at* (a world position); off the map every bit is set.
- `vent_gas(at: Vector2) -> int`: The gas (VentSpot.Gas) of the vent whose middle pixel is *at*, or VentSpot.NONE.
- `vent_near(at: Vector2, reach: int) -> Vector2`: The middle of the open vent nearest *at*, at most *reach* px away on each axis, or Vector2.INF when there is none.
- `static from_terrain(terrain: PackedByteArray, world_size: int) -> WorldMasks`: The same masks worked out on the CPU from a world image (4 bytes a pixel, material in the first), for unit tests; the game reads them from the GPU.

## Uses

[BuildingLayout](BuildingLayout.md), [PixelMaterial](PixelMaterial.md), [VentSpot](VentSpot.md)

## Used by

[BotPlayer](BotPlayer.md), [Buildings](Buildings.md), [Main](Main.md), [NoiseMap](NoiseMap.md), [PlayerActions](PlayerActions.md)

## Tested by

[bench_bot_scenarios](bench_bot_scenarios.md), [test_bot](test_bot.md), [test_building_layout](test_building_layout.md), [test_extractor](test_extractor.md), [test_noise](test_noise.md)
