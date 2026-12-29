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
- `test_a_frost_aura_chills() -> void`
- `test_an_acid_aura_corrodes() -> void`
- `test_a_poison_aura_poisons() -> void`
- `test_a_lightning_aura_hits_wet_enemies_harder() -> void`
- `test_the_drill_carries_a_refinerys_element() -> void`
- `test_the_charge_carries_a_refinerys_element() -> void`
- `test_a_frost_charge_leaves_no_fire_and_spares_our_buildings() -> void`
- `test_a_plain_charge_leaves_no_element() -> void`
- `test_a_lightning_charge_hits_wet_enemies_harder() -> void`
- `test_the_charge_carries_its_element_to_the_horde() -> void`
- `test_the_emitter_carries_a_refinerys_element() -> void`
- `test_the_sprayer_with_frost_freezes_what_it_wets() -> void`
- `test_changing_the_refinerys_element_changes_the_shots() -> void`

## Private methods

`_fuelled_refinery`, `_armed`, `_target`, `_charged`, `_check_status`, `_most_fire`

## Uses

[BuildingCatalog](BuildingCatalog.md), [BuildingLayout](BuildingLayout.md), [ElementCatalog](ElementCatalog.md), [EnemyCatalog](EnemyCatalog.md), [PixelMaterial](PixelMaterial.md), [ScenarioTest](ScenarioTest.md), [StatusCatalog](StatusCatalog.md)
