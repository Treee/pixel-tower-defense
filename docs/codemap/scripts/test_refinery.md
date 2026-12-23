# test_refinery

`test/unit/test_refinery.gd` · extends `GutTest`

Fire refinery auras (user, 2026-12-21; roster step 3): a built, connected refinery with fuel gives turrets within BuildingCatalog.REFINERY_AURA Fire and tops their element charges up, paying one fuel per build power's worth of the turret's shots.

## Constants

`CORE_AT: Vector2 = Vector2(64, 64)`

## Methods

- `before_each() -> void`
- `test_a_turret_in_the_aura_gets_fire_and_charges() -> void`
- `test_a_turret_out_of_the_aura_gets_nothing() -> void`
- `test_a_charged_turret_is_not_topped_up() -> void`
- `test_fuel_limits_the_charges() -> void`
- `test_an_empty_refinery_still_gives_its_element_but_no_charges() -> void`
- `test_a_refinery_asks_the_network_for_fuel() -> void`
- `test_a_new_refinery_makes_fire_and_the_player_can_change_it() -> void`
- `test_only_refineries_take_an_element() -> void`
- `test_turrets_follow_the_refinerys_element() -> void`
- `test_the_nearest_refinery_decides_and_feeds() -> void`
- `test_selling_a_refinery_forgets_its_element() -> void`

## Private methods

`_built`, `_refinery`, `_no_charges`

## Uses

[BuildingCatalog](BuildingCatalog.md), [BuildingLayout](BuildingLayout.md), [Buildings](Buildings.md), [ElementCatalog](ElementCatalog.md), [RunState](RunState.md)
