# test_network

`test/unit/test_network.gd` · extends `GutTest`

Network: relays link within range, buildings hang off connected relays, the tree runs home and add_building / remove_building match a full rebuild.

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
- `test_buildings_link_straight_to_the_core() -> void`
- `test_unbuilt_transmitter_does_not_relay() -> void`
- `test_cut_chain_disconnects_the_rest() -> void`
- `test_the_tree_runs_home_through_the_relays() -> void`
- `test_relays_in_reach_are_the_connected_ones_near_a_point() -> void`
- `test_blueprint_transmitters_relay_in_the_planned_network() -> void`
- `test_planned_anchor_is_the_nearest_planned_relay_in_reach() -> void`
- `test_links_follow_the_current_relays() -> void`
- `test_drawn_links_are_the_tree() -> void`
- `test_adding_and_removing_one_building_matches_a_rebuild() -> void`
- `test_children_and_anchors_follow_each_rebuild() -> void`

## Private methods

`_built`, `_linked`, `_assert_same_as_rebuild`

## Uses

[BuildingCatalog](BuildingCatalog.md), [BuildingLayout](BuildingLayout.md), [Network](Network.md)
