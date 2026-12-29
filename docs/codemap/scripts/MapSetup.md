# MapSetup

`game/map_setup.gd` · extends `RefCounted`

The map the next run starts on, picked in the debug map builder. A new map restarts the run (the scene reloads), and static variables outlive the reload, so main reads them in _ready. Empty values mean "as main.tscn says" (a fresh random cocoon map).

## Properties

- `static terrain: TerrainSettings = null`: Generator settings for the next map (null = the scene's preset).
- `static map_seed: int = -1`: The next map's seed (-1 = random).
- `static hollow: float = -1.0`: Hollow radius around the core (negative = the scene's value).
- `static map_path: String = ""`: A saved map to load instead of generating one ("" = none).
- `static run_seed: int = -1`: The run's seed for waves, nests and dens (-1 = random). Unlike map_seed it stays until cleared: scenario tests set it so every run rolls the same waves.

## Methods

- `static clear() -> void`

## Uses

[TerrainSettings](TerrainSettings.md)

## Used by

[Main](Main.md), [ScaleBase](ScaleBase.md)

## Tested by

[bench_bot_scenarios](bench_bot_scenarios.md), [bench_pace_scenarios](bench_pace_scenarios.md), [bench_surface_scenarios](bench_surface_scenarios.md), [ScenarioTest](ScenarioTest.md), [test_pocket_scenarios](test_pocket_scenarios.md), [test_sandbox_tools](test_sandbox_tools.md)
