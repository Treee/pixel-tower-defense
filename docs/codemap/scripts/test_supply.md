# test_supply

`test/unit/test_supply.gd` · extends `GutTest`

Build power supply: the pool, ammo as build power, overdrive, and who gets the next packet (each relay's supply mode and connection order).

## Properties

- `state: RunState`
- `buildings: Buildings`

## Constants

`CORE_AT: Vector2 = Vector2(64, 64)`

## Methods

- `before_each() -> void`
- `test_first_come_is_the_default_and_finishes_the_oldest_first() -> void`
- `test_round_robin_serves_connections_in_turn() -> void`
- `test_connection_order_decides_who_goes_first() -> void`
- `test_each_relay_has_its_own_mode() -> void`
- `test_packets_draw_from_the_pool_and_production_refills_it() -> void`
- `test_a_full_pool_burns_no_rubble() -> void`
- `test_build_power_becomes_shots_at_the_turret() -> void`
- `test_ammo_efficiency_gives_more_shots_per_build_power() -> void`
- `test_a_full_link_does_not_hold_up_other_branches() -> void`
- `test_link_capacity_upgrade_and_overdrive_widen_links() -> void`
- `test_placing_costs_rubble_and_selling_refunds_it() -> void`
- `test_placing_is_refused_without_the_rubble() -> void`
- `test_each_generator_costs_more_and_design_softens_the_rise() -> void`
- `test_overdrive_doubles_output_and_costs_rubble() -> void`
- `test_packets_through_a_transmitter_level_it_and_widen_its_links() -> void`
- `test_transmitters_ship_full_loads_at_once_and_part_loads_after_a_wait() -> void`
- `test_a_packet_on_a_cut_link_is_lost_and_its_target_asks_again() -> void`
- `test_a_packet_whose_way_ahead_is_cut_turns_at_its_relay() -> void`
- `test_parallel_transmitters_share_the_load() -> void`
- `test_a_packet_routes_round_a_lost_transmitter() -> void`
- `test_ammo_does_not_wait_behind_a_long_build_order() -> void`
- `test_queues_take_turns() -> void`
- `test_transmitter_blueprints_are_built_before_older_ones() -> void`
- `test_relay_connections_update_after_the_network_changes() -> void`

## Private methods

`_run`, `_power_sent`, `_built_transmitter`, `_packet_to`

## Uses

[BuildingCatalog](BuildingCatalog.md), [BuildingLayout](BuildingLayout.md), [Buildings](Buildings.md), [Network](Network.md), [RelayLevels](RelayLevels.md), [ResourceCatalog](ResourceCatalog.md), [RunState](RunState.md), [SupplyScheduler](SupplyScheduler.md), [UpgradeCatalog](UpgradeCatalog.md)
