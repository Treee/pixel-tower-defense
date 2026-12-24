# test_overlays

`test/unit/test_overlays.gd` · extends `GutTest`

Map overlays (DESIGN.md "Overlays"): the firepower field, which layer shows (chosen by hand or brought by a tool), and the choice kept in the preferences.

## Constants

`MAP_OVERLAYS: PackedScene = preload("res://game/overlays/map_overlays.tscn")`, `TEST_PATH: String = "user://test_overlay_preferences.cfg"`

## Methods

- `after_each() -> void`
- `test_firepower_adds_dps_where_ranges_overlap() -> void`
- `test_firepower_stays_inside_the_grid() -> void`
- `test_firepower_picture_is_clear_where_nothing_reaches() -> void`
- `test_one_layer_shows_at_a_time() -> void`
- `test_a_tool_layer_covers_the_chosen_one_until_put_down() -> void`
- `test_unknown_layer_counts_as_none() -> void`
- `test_active_changed_reports_shown_and_chosen() -> void`
- `test_developer_layers_only_with_dev_tools() -> void`
- `test_tools_bring_their_overlay() -> void`
- `test_power_coverage_marks_what_relays_reach() -> void`
- `test_power_coverage_powered_wins_over_dark_and_planned() -> void`
- `test_overlay_choice_is_kept_between_runs() -> void`

## Private methods

`_overlays`

## Uses

[BuildController](BuildController.md), [BuildingCatalog](BuildingCatalog.md), [FirepowerLayer](FirepowerLayer.md), [Main](Main.md), [MapOverlays](MapOverlays.md), [NoiseLayer](NoiseLayer.md), [PowerLayer](PowerLayer.md), [UiPreferences](UiPreferences.md)
