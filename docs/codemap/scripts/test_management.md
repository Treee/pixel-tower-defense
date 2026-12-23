# test_management

`test/unit/test_management.gd` · extends `GutTest`

Phase 2 UI: the upgrades drawer's buy states and grouping, resource pins, the build catalog and the Hud's window rules (one drawer at a time, Escape closes the topmost).

## Constants

`UPGRADE_DRAWER: PackedScene = preload("res://game/ui/hud/upgrade_drawer.tscn")`, `BUILD_CATALOG: PackedScene = preload("res://game/ui/build_catalog.tscn")`, `PREFS_PATH: String = "user://test_management_preferences.cfg"`

## Methods

- `before_each() -> void`
- `after_each() -> void`
- `test_a_cheap_economy_track_is_available() -> void`
- `test_short_of_the_currency() -> void`
- `test_a_locked_turrets_tracks_say_locked() -> void`
- `test_a_level_above_the_cap_needs_storage() -> void`
- `test_a_bought_unlock_is_maxed() -> void`
- `test_every_track_is_listed_once_with_unlocks_first() -> void`
- `test_the_drawer_counts_what_can_be_bought() -> void`
- `test_the_drawer_filters_by_search_and_can_buy() -> void`
- `test_the_drawer_shows_one_tab_at_a_time() -> void`
- `test_pins_save_by_name_and_skip_unknown_ones() -> void`
- `test_the_catalog_has_a_tile_per_tool_and_filters() -> void`
- `test_picking_a_tile_selects_the_tool_and_closes() -> void`
- `test_locked_tiles_are_disabled() -> void`

## Uses

[BuildCatalog](BuildCatalog.md), [BuildController](BuildController.md), [BuildingCatalog](BuildingCatalog.md), [ResourceCatalog](ResourceCatalog.md), [RunState](RunState.md), [UiPreferences](UiPreferences.md), [UpgradeCatalog](UpgradeCatalog.md), [UpgradeDrawer](UpgradeDrawer.md), [UpgradeRow](UpgradeRow.md)
