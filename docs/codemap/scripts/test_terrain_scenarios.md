# test_terrain_scenarios

`test/scenarios/test_terrain_scenarios.gd` · extends [ScenarioTest](ScenarioTest.md)

Terrain depth bench (user, 2026-12-23; DESIGN.md "Look and lighting", "Terrain depth"): one fixed piece of land with every kind of height change, screenshot at four times of day, so each change to the terrain look can be compared with the last. Looks are judged by eye from the screenshots in SHOTS_DIR.

The land (world px, 256 px arena, the core in the middle on the lower plain):
- an upper plain (HIGH levels) across the top and a lower plain (LOW) below, two tiers apart, meeting along EDGE_Y:
- left of x 100 a sheer cliff (the whole drop in 2 px),
- x 100-166 a steep bank (the drop over 12 px),
- right of x 218 a cliff again;
- a ramp: a tongue of land running down from the upper plain onto the lower one (x 172-212), with a short steep shoulder on each side;
- a round knoll on the lower plain (bottom left);
- rolling hills (bottom right).

Also here: sight across the cliff on the bench (turrets below see the upper plain poorly, turrets above see the lower one well), and the look's GPU cost and look on the real surface map.

## Constants

- `LOW: float = 4.0`: Heights in levels (TerrainSettings.TIER_LEVELS per tier): the plains sit in tiers 1 and 3.
- `EDGE_Y: float = 72.0`: Where the upper plain ends (world px).
- `RAMP_LEFT: float = 172.0`: The ramp: its x range, how far down it runs and how wide its shoulders are (px).
- `KNOLL_AT: Vector2 = Vector2(60.0, 190.0)`: The knoll: its middle, radius (px) and height (levels).
- `HILLS_FROM: Vector2 = Vector2(130.0, 155.0)`: The rolling hills: where they start (px), their height (levels) and how far apart (px).
- `TIMES: Dictionary[String, float]`: Times of day to screenshot (DayCycle.time_of_day): morning, noon, evening, night.
- `CLOSE_UP: Vector2 = Vector2(200.0, 96.0)`: The close-up's middle (world px) and how many px it shows each way.
- `BELOW_GUN: Vector2 = Vector2(40.5, 80.5)`: Sight across the sheer cliff (world px; the cliff drops from y 72 to 74 left of x 100): a gun on the lower plain 8 px below the edge and its target on the upper plain 4 px behind it, and a gun on the upper plain at the lip and its target out on the lower plain, 20 px away. (Eyes are 1 level up, so the lip hides the cliff's foot: from the lip the gun sees the lower plain from about 14 px out, from 3.5 px back only from about 26 px; measured 2026-12-23.)
- `DEPTH_BUDGET_MS: float = 1.5`: The light passes' GPU time with terrain depth may cost at most this much more than without it (ms a tick, full 1024² surface map). Wide: GPU timings vary run to run.

Also: `BENCH_ARENA: int = 256`, `HIGH: float = 12.0`, `RAMP_RIGHT: float = 212.0`, `RAMP_LENGTH: float = 56.0`, `SHOULDER: float = 4.0`, `KNOLL_RADIUS: float = 30.0`, `KNOLL_HEIGHT: float = 6.0`, `HILLS_HEIGHT: float = 6.0`, `HILLS_SPACING: Vector2 = Vector2(48.0, 40.0)`, `CLOSE_UP_RADIUS: float = 48.0`, `BELOW_TARGET: Vector2 = Vector2(40.5, 68.5)`, `ABOVE_GUN: Vector2 = Vector2(80.5, 70.5)`, `ABOVE_TARGET: Vector2 = Vector2(80.5, 90.5)`

## Methods

- `static bench_height(x: float, y: float) -> float`: The bench's height at world pixel (*x*, *y*), in levels.
- `static bench_heights(size: int, dig_limit: float) -> PackedByteArray`: The bench as the rg32f height image GpuWorld.debug_set_heights takes, for a world *size* px square.
- `test_terrain_look_bench() -> void`
- `test_sight_across_the_cliff() -> void`
- `test_terrain_depth_on_the_surface_map() -> void`

## Private methods

`_set_time_of_day`, `_start_bench`, `_gun_at`, `_hits_on`

## Uses

[BuildingCatalog](BuildingCatalog.md), [BuildingLayout](BuildingLayout.md), [ScenarioTest](ScenarioTest.md), [TerrainSettings](TerrainSettings.md)
