# test_perf_scenarios

`test/scenarios/test_perf_scenarios.gd` · extends [ScenarioTest](ScenarioTest.md)

Performance at scale: CPU cost per part (FrameCosts) of a big built network, measured in the real game. Budgets are per frame, in ms, on the dev machine (RTX 2080); a failing budget names the part that went over and prints the whole table.

## Constants

- `GRID_STEP: float = 20.0`: Transmitters on a grid this far apart (link range 24), out to GRID_RADIUS from the core.
- `AROUND: Array[Vector2]`: Where the other buildings go around each transmitter.
- `TARGET_BUILDINGS: int = 720`: About the big runs' mix (run 17, bot runs): ~250 relays, ~50 generators, the rest turrets.
- `BUILDINGS_BUDGET_MS: float = 8.0`: Budget for the CPU side of the buildings (production + the supply step, which runs every Buildings.supply_interval), per frame. A 60 fps frame is 16.7 ms for everything.
- `SPOKES: int = 16`: Spokes: single transmitter chains out from the core, like the bot builds them (few links, so they fill up under load).

Also: `GRID_RADIUS: float = 190.0`, `TURRETS: Array[int]`, `GENERATOR_EVERY: int = 9`

## Methods

- `before_each() -> void`
- `test_a_big_grid_network_supplying_ammo_stays_in_budget() -> void`
- `test_big_spoke_chains_supplying_ammo_stay_in_budget() -> void`
- `test_a_big_network_under_attack_stays_in_budget() -> void`: A late run's fight (user's bot run, W17: dispatch spikes of 30-48 ms at ~680 buildings): the big grid network with blueprints still queued, under attack from all sides, so turrets burn ammo and ask again all the time and enemies wear buildings.

## Private methods

`_grid_spots`, `_spoke_spots`, `_big_network`, `_measure_network`

## Uses

[BuildingCatalog](BuildingCatalog.md), [BuildingLayout](BuildingLayout.md), [EnemyCatalog](EnemyCatalog.md), [FrameCosts](FrameCosts.md), [FrameStats](FrameStats.md), [ResourceCatalog](ResourceCatalog.md), [ScenarioTest](ScenarioTest.md)
