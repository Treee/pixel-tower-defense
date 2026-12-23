# test_network

`test/unit/test_network.gd` · extends `GutTest`

Network: relays link within range, buildings hang off connected relays, packets route through the relay chain.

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
- `test_path_from_core_runs_through_relays_to_target() -> void`
- `test_path_between_branches_meets_at_shared_relay() -> void`
- `test_path_is_empty_when_target_is_cut_off() -> void`
- `test_blueprint_transmitters_relay_in_the_planned_network() -> void`
- `test_planned_anchor_is_the_nearest_planned_relay_in_reach() -> void`
- `test_has_link_follows_the_current_links() -> void`
- `test_next_hops_lead_one_relay_at_a_time() -> void`
- `test_side_by_side_relays_link_and_both_lead_on() -> void`
- `test_mesh_links_only_the_nearest_few() -> void`
- `test_no_mesh_leaves_the_tree() -> void`
- `test_children_and_paths_follow_each_rebuild() -> void`

## Private methods

`_built`

## Uses

[BuildingCatalog](BuildingCatalog.md), [BuildingLayout](BuildingLayout.md), [Network](Network.md)
