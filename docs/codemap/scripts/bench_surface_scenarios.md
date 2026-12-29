# bench_surface_scenarios

`test/scenarios/bench_surface_scenarios.gd` · extends [ScenarioTest](ScenarioTest.md)

What the surface world's trees and pockets cost, and what pockets do to the bot (issue #4). Numbers only, on the full 1024² map: .\test\scenarios\run_scenarios.ps1 -Bench -Select bench_surface

## Constants

- `POCKET_RINGS: Array[float] = [40.0, 58.0, 76.0]`: Pockets stamped round the core for the bot to run into, and how long it plays.

Also: `TICKS: int = 240`, `MAPS: int = 12`, `POCKETS_PER_RING: int = 8`, `BOT_MINUTES: float = 8.0`, `SPEED: float = 3.0`, `RUN_SEEDS: Array[int] = [4242, 1717]`

## Methods

- `before_each() -> void`
- `test_brush_painting_cost() -> void`
- `test_generator_pocket_cost() -> void`: The generator's tick with and without pockets (their chance at 0 skips the rock checks).
- `test_bot_on_pockets() -> void`: The bot on the same map and seed, with and without pockets where it builds.

## Private methods

`_gpu_times`, `_timing`, `_bot_on_pockets`

## Uses

[BiomeCatalog](BiomeCatalog.md), [MapSetup](MapSetup.md), [PixelMaterial](PixelMaterial.md), [ScenarioTest](ScenarioTest.md)
