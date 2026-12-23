# test_network

`test/unit/test_network.gd` · extends `GutTest`

Network, the power field: every built transmitter (and the core) powers its reach, with no chain back to the core; placement needs a planned relay in reach; add_building / remove_building match a full rebuild.

## Properties

- `layout: BuildingLayout`
- `network: Network`

## Constants

`CORE_AT: Vector2 = Vector2(64, 64)`

## Methods

- `before_each() -> void`
- `test_building_near_core_is_linked_and_far_one_is_not() -> void`
- `test_transmitter_chain_extends_reach() -> void`
- `test_only_transmitters_relay() -> void`
- `test_buildings_hang_off_the_core() -> void`
- `test_unbuilt_transmitter_does_not_relay() -> void`
- `test_a_lone_transmitter_powers_its_reach_with_no_chain_home() -> void`
- `test_relays_in_reach_are_the_connected_ones_near_a_point() -> void`
- `test_blueprint_transmitters_relay_in_the_planned_network() -> void`
- `test_planned_anchor_is_the_nearest_planned_relay_in_reach() -> void`
- `test_adding_and_removing_one_building_matches_a_rebuild() -> void`
- `test_a_relay_carries_nothing_when_everything_near_has_another() -> void`

## Private methods

`_built`, `_assert_same_as_rebuild`

## Uses

[BuildingCatalog](BuildingCatalog.md), [BuildingLayout](BuildingLayout.md), [Network](Network.md)
