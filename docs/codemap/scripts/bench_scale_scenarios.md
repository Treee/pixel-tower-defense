# bench_scale_scenarios

`test/scenarios/bench_scale_scenarios.gd` · extends [ScenarioTest](ScenarioTest.md)

Scale bench (user, 2026-12-23: the goal is 100k turrets): fills a 2048² blank map with N buildings packed at the minimum spacing (a transmitter every 24 px, a generator every 9th spot, turrets for the rest), all built, then times each CPU part (FrameCosts) idle, while magazines loaded, and in a fight. It reports rather than judges: the numbers say which part breaks first as N grows. A bench, not a test (the bench_ prefix keeps it out of the normal run): `.\test\scenarios\run_scenarios.ps1 -Bench -Test 10k`, one step at a time.

A 1024² map holds at most ~29,000 buildings at 6 px spacing, so 100k needs 2048².

## Constants

- `WORLD: int = 2048`: World side for every step (rounded to the arena step by ScenarioTest).
- `STEP: float = 6.0`: Spots on a square grid this far apart (Buildings.spacing).
- `RELAY_EVERY: int = 4`: A transmitter on every RELAY_EVERY-th grid line both ways (24 px apart, link range 28).
- `MEASURE_SECONDS: float = 3.0`: Seconds measured in each phase.

Also: `GENERATOR_EVERY: int = 9`, `TURRETS: Array[int]`

## Methods

- `before_each() -> void`
- `test_scale_2k() -> void`
- `test_scale_10k() -> void`
- `test_scale_30k() -> void`
- `test_scale_100k() -> void`

## Private methods

`_spots`, `_fill`, `_load`, `_phase`, `_bench`

## Uses

[BuildingCatalog](BuildingCatalog.md), [BuildingLayout](BuildingLayout.md), [EnemyCatalog](EnemyCatalog.md), [FrameStats](FrameStats.md), [ScenarioTest](ScenarioTest.md)
