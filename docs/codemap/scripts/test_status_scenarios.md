# test_status_scenarios

`test/scenarios/test_status_scenarios.gd` · extends [ScenarioTest](ScenarioTest.md)

Enemy status (user, 2026-12-21; build order step 2): the per-enemy status buffer, the Sprayer's wet and push-back, and what a turret's element field does to the enemies it hits. Here elements are set on the turret directly with plenty of charges (GpuWorld.set_turret_element + add_element_shots; refinery auras are in test_refinery_scenarios.gd), and statuses with no source yet by GpuWorld.debug_set_status.

## Constants

- `TARGET: Vector2 = Vector2(28, 0)`: 8 px east of the turret: in every turret's reach, inside the Sprayer's cone.

Also: `TURRET_SPOT: Vector2 = Vector2(20, 0)`

## Methods

- `test_the_sprayer_wets_and_pushes_enemies_back() -> void`
- `test_frost_chills_a_dry_enemy_and_freezes_a_wet_one() -> void`
- `test_fire_shots_burn_on_after_the_turret_is_gone() -> void`
- `test_wet_puts_burning_out() -> void`
- `test_corroded_enemies_take_more_damage() -> void`
- `test_poison_wears_hp_down_and_runs_out() -> void`

## Private methods

`_armed`, `_target`, `_median`

## Uses

[BuildingCatalog](BuildingCatalog.md), [BuildingLayout](BuildingLayout.md), [ElementCatalog](ElementCatalog.md), [EnemyCatalog](EnemyCatalog.md), [ScenarioTest](ScenarioTest.md), [StatusCatalog](StatusCatalog.md)
