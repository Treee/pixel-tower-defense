# test_upgrades

`test/unit/test_upgrades.gd` · extends `GutTest`

Upgrade tracks: costs and effects from UpgradeCatalog, levels bought in RunState (economy with rubble, combat and unlocks with ore).

## Properties

- `state: RunState`

## Methods

- `before_each() -> void`
- `test_cost_grows_per_level() -> void`
- `test_scale_adds_a_step_per_level() -> void`
- `test_a_run_starts_at_level_zero() -> void`
- `test_buying_spends_ore_and_raises_the_level() -> void`
- `test_buying_refuses_without_enough_ore() -> void`
- `test_buying_stops_at_the_max_level() -> void`
- `test_reset_clears_levels() -> void`
- `test_combat_and_unlock_tracks_map_to_turret_kinds() -> void`
- `test_a_run_starts_with_only_the_gun_unlocked() -> void`
- `test_locked_turret_tracks_wait_for_the_unlock() -> void`
- `test_economy_costs_rubble_and_combat_costs_ore() -> void`
- `test_debris_efficiency_and_generator_rise_levels() -> void`
- `test_storage_tracks_cost_rubble_and_raise_the_cap() -> void`
- `test_storage_outgrows_every_price() -> void`
- `test_catalog_tables_match() -> void`
- `test_a_level_above_the_cap_needs_storage_first() -> void`
- `test_every_track_is_on_one_of_three_tabs() -> void`
- `test_sight_tracks() -> void`
- `test_magazine_size_raises_every_turrets_magazine() -> void`
- `test_flame_is_a_turret_with_its_own_tracks_and_unlock() -> void`

## Uses

[BuildController](BuildController.md), [BuildingCatalog](BuildingCatalog.md), [Buildings](Buildings.md), [QuickbarLayout](QuickbarLayout.md), [ResourceCatalog](ResourceCatalog.md), [RunState](RunState.md), [UpgradeCatalog](UpgradeCatalog.md)
