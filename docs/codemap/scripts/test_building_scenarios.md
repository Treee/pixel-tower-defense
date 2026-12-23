# test_building_scenarios

`test/scenarios/test_building_scenarios.gd` · extends [ScenarioTest](ScenarioTest.md)

Building in a real game: what placing costs, what the network builds, what selling gives back, and where the player's rules refuse a spot.

## Constants

`GUN_SPOT: Vector2 = Vector2(20, 0)`

## Methods

- `test_a_gun_costs_its_rubble_and_the_network_builds_it() -> void`
- `test_selling_gives_the_placement_cost_back() -> void`
- `test_the_player_rules_refuse_bad_spots() -> void`
- `test_generators_cost_more_each() -> void`
- `test_locked_turrets_cant_be_built() -> void`

## Uses

[BuildingCatalog](BuildingCatalog.md), [BuildingLayout](BuildingLayout.md), [ResourceCatalog](ResourceCatalog.md), [ScenarioTest](ScenarioTest.md)
