# test_hardness_scenarios

`test/scenarios/test_hardness_scenarios.gd` · extends [ScenarioTest](ScenarioTest.md)

Rock hardness tiers (build order step 4, 2026-12-21; DESIGN.md "Hardness tiers"): stone comes as soft dirt (2 HP a pixel), stone (4) or hard rock (12). The cave world grows harder with distance from the core, and the same turret digs dirt fastest and hard rock slowest.

## Constants

- `BLOCK_AT: Vector2 = Vector2(30.0, 0.0)`: A block east of the core, a gun between it and the core (as in test_dig_scenarios.gd).

Also: `BLOCK_HALF: int = 4`, `GUN_AT: Vector2 = Vector2(14.0, 0.0)`

## Methods

- `test_dirt_digs_fastest_and_hard_rock_slowest() -> void`
- `test_the_cave_world_hardens_away_from_the_core() -> void`

## Private methods

`_paint_block`, `_count`, `_dug`, `_tier_shares`

## Uses

[BuildingCatalog](BuildingCatalog.md), [BuildingLayout](BuildingLayout.md), [PixelMaterial](PixelMaterial.md), [ScenarioTest](ScenarioTest.md)
