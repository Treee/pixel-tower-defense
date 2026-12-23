# test_ui_foundation

`test/unit/test_ui_foundation.gd` · extends `GutTest`

The UI groundwork: preferences (display settings saved between runs) and code-made icons.

## Constants

`TEST_PATH: String = "user://test_preferences.cfg"`

## Methods

- `after_each() -> void`
- `test_resolutions_are_16_by_9_smallest_first() -> void`
- `test_fit_keeps_a_size_that_fits() -> void`
- `test_fit_falls_back_to_the_largest_that_fits() -> void`
- `test_settings_survive_a_save_and_load() -> void`
- `test_the_core_color_is_kept_opaque_and_falls_back_to_cyan() -> void`
- `test_unknown_values_fall_back_to_defaults() -> void`
- `test_building_icons_match_the_glyphs_the_gpu_draws() -> void`
- `test_every_building_tool_and_resource_has_an_icon() -> void`
- `test_icons_are_scaled_and_cached() -> void`
- `test_unknown_content_gets_the_missing_icon() -> void`
- `test_rows_image_reads_lit_and_shaded_pixels() -> void`

## Uses

[BuildController](BuildController.md), [BuildingCatalog](BuildingCatalog.md), [ResourceCatalog](ResourceCatalog.md), [UiIcons](UiIcons.md), [UiPreferences](UiPreferences.md)
