# test_refinery_scenarios

`test/scenarios/test_refinery_scenarios.gd` · extends [ScenarioTest](ScenarioTest.md)

The Fire refinery's aura (user, 2026-12-21; roster step 3), across the whole game: the network fills the refinery with fuel, turrets within its aura get Fire charges and set enemies burning, the Sprayer turns flamethrower; out of the aura, shots stay plain.

## Constants

- `REFINERY_SPOT: Vector2 = Vector2(20, -8)`: 8 px north of the turret: inside the aura, and still linked to the core.

Also: `TURRET_SPOT: Vector2 = Vector2(20, 0)`, `TARGET: Vector2 = Vector2(28, 0)`

## Methods

- `test_a_turret_in_the_aura_sets_enemies_burning() -> void`
- `test_without_a_refinery_shots_stay_plain() -> void`
- `test_the_sprayer_in_the_aura_throws_flames() -> void`

## Private methods

`_fuelled_refinery`, `_armed`, `_target`

## Uses

[BuildingCatalog](BuildingCatalog.md), [BuildingLayout](BuildingLayout.md), [ElementCatalog](ElementCatalog.md), [EnemyCatalog](EnemyCatalog.md), [PixelMaterial](PixelMaterial.md), [ScenarioTest](ScenarioTest.md), [StatusCatalog](StatusCatalog.md)
