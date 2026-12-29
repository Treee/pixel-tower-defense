# test_supply

`test/unit/test_supply.gd` · extends `GutTest`

The power grid (DESIGN.md "Power grid", 2026-12-23): one pool everything with power draws from (ammo, then repair, then construction), local build rates (the core and each transmitter add to what is in their reach, every site builds itself), dark transmitters, transmitter levels, stores going home, overdrive and placement costs.

## Properties

- `state: RunState`
- `buildings: Buildings`

## Constants

`CORE_AT: Vector2 = Vector2(64, 64)`

## Methods

- `before_each() -> void`
- `test_turrets_refill_from_the_pool_and_production_refills_it() -> void`
- `test_a_turret_refills_at_the_refill_rate() -> void`
- `test_ammo_efficiency_gives_more_shots_per_build_power() -> void`
- `test_a_short_pool_serves_ammo_before_construction() -> void`
- `test_a_relay_repairs_before_it_builds() -> void`
- `test_transmitter_blueprints_are_built_before_others() -> void`
- `test_the_core_and_transmitters_add_their_rate_in_their_reach() -> void`
- `test_more_transmitters_build_faster() -> void`
- `test_a_relay_splits_its_rate_evenly() -> void`
- `test_buildings_out_of_every_reach_build_repair_and_refill_on_their_own() -> void`
- `test_a_dark_transmitter_only_slows_the_work_near_it() -> void`
- `test_transmitters_level_up_from_building() -> void`
- `test_stores_go_home_at_once_with_power_and_wait_without() -> void`
- `test_a_full_turret_is_refilled_once_a_read_shows_it_fired() -> void`
- `test_a_slow_sweep_reaches_every_building_and_keeps_what_was_sent() -> void`
- `test_generators_are_counted_as_they_come_and_go() -> void`
- `test_flow_is_shown_from_the_relay_to_what_it_feeds() -> void`
- `test_placing_costs_rubble_and_selling_refunds_it() -> void`
- `test_placing_is_refused_without_the_rubble() -> void`
- `test_each_generator_costs_more_and_design_softens_the_rise() -> void`
- `test_overdrive_doubles_output_and_build_rates_and_costs_rubble() -> void`
- `test_grid_upgrades_raise_their_own_rates() -> void`
- `test_buying_past_the_building_limit_charges_nothing() -> void`

## Private methods

`_run`, `_built`, `_empty_gun`, `_read_level`, `_empty_pool`, `_darken`

## Uses

[BuildingCatalog](BuildingCatalog.md), [BuildingLayout](BuildingLayout.md), [Buildings](Buildings.md), [Network](Network.md), [RelayLevels](RelayLevels.md), [ResourceCatalog](ResourceCatalog.md), [RunState](RunState.md), [UpgradeCatalog](UpgradeCatalog.md)
