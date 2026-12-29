# bench_pace_scenarios

`test/scenarios/bench_pace_scenarios.gd` · extends [ScenarioTest](ScenarioTest.md)

The real pace of progression, to compare with ProgressionSim (issue #56): the bot plays runs on the surface as a new player would (turrets locked, no tech), its lifetime progress carried from run to run, buying the cheapest tech level as soon as it can, as the simulator does. One line a game minute, one per milestone and purchase, one "PACE RUN" line per run; it judges nothing. Times are game time, so at 1x speed. One test per seed, so they can be started one by one: .\test\scenarios\run_scenarios.ps1 -Bench -Select bench_pace -Test seed_a

## Constants

`RUNS: int = 2`, `RUN_MINUTES: float = 30.0`, `SPEED: float = 3.0`

## Methods

- `test_seed_a() -> void`
- `test_seed_b() -> void`
- `test_seed_c() -> void`

## Private methods

`_campaign`, `_run`, `_buy_cheapest`, `_price`, `_levels`, `_note`, `_remove_saves`

## Uses

[BuildingCatalog](BuildingCatalog.md), [LifetimeProgress](LifetimeProgress.md), [Main](Main.md), [MapSetup](MapSetup.md), [MilestoneCatalog](MilestoneCatalog.md), [ProgressionSim](ProgressionSim.md), [ScenarioTest](ScenarioTest.md), [TechCatalog](TechCatalog.md)
