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
- `test_field_changed_hands_the_picture_on_and_clears_it() -> void`
- `test_a_field_built_on_a_worker_shows_once_it_is_done() -> void`
- `test_a_built_field_is_taken_once_and_dropped_when_out_of_date() -> void`
- `test_chevrons_point_along_the_route() -> void`
- `test_developer_layers_only_with_dev_tools() -> void`
- `test_tools_bring_their_overlay() -> void`
- `test_power_coverage_marks_what_relays_reach() -> void`
- `test_build_speed_adds_up_where_transmitters_overlap() -> void`
- `test_power_coverage_powered_wins_over_dark_and_planned() -> void`
- `test_overlay_choice_is_kept_between_runs() -> void`
- `test_every_preset_follows_the_strength_scheme() -> void`
- `test_layers_of_one_meaning_share_their_colors() -> void`
- `test_another_palette_recolors_every_layer_and_the_legend() -> void`
- `test_planned_and_dark_cover_are_patterns() -> void`
- `test_cell_index_finds_the_cell_under_a_world_spot() -> void`
- `test_firepower_tooltip_reads_the_cell_under_the_cursor() -> void`
- `test_power_tooltip_names_each_cover() -> void`
- `test_noise_tooltip_reads_the_noise_map() -> void`
- `test_route_walks_down_the_field_to_the_core() -> void`
- `test_route_does_not_cut_a_corner_past_a_wall() -> void`
- `test_route_from_a_burrow_in_rock_starts_next_to_it() -> void`
- `test_route_off_the_grid_is_empty() -> void`
- `test_route_picture_is_brighter_where_routes_meet() -> void`
- `test_routes_tooltip_names_nests_and_dens() -> void`
- `test_fighting_heat_shows_cool_to_hot_and_hides_the_faintest() -> void`
- `test_fighting_heat_reads_the_activity_map() -> void`

## Private methods

`_overlays`, `_routes_field`

## class StubField extends `OverlayLayer`

A layer whose field is always a fresh 4×4 picture.

### Methods

- `_init() -> void`
- `field() -> Image`

## class StubBuilt extends `OverlayLayer`

A layer whose field is a picture of the given size built on a worker thread.

### Properties

- `size: int = 4`

### Methods

- `_init() -> void`
- `field() -> Image`
- `static build(side: int) -> Image`

### Private methods

`_take_build`

## Uses

[ActivityMap](ActivityMap.md), [BuildController](BuildController.md), [BuildingCatalog](BuildingCatalog.md), [FightingLayer](FightingLayer.md), [FirepowerLayer](FirepowerLayer.md), [GpuWorld](GpuWorld.md), [Main](Main.md), [MapOverlays](MapOverlays.md), [NoiseLayer](NoiseLayer.md), [NoiseMap](NoiseMap.md), [OverlayLayer](OverlayLayer.md), [OverlayPalette](OverlayPalette.md), [PowerLayer](PowerLayer.md), [RoutesLayer](RoutesLayer.md), [UiPreferences](UiPreferences.md)
