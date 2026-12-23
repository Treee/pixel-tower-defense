# test_floating_hud

`test/unit/test_floating_hud.gd` · extends `GutTest`

The floating HUD's modules: what each shows for the state it's given.

## Constants

`CORE_RESOURCES: PackedScene = preload("res://game/ui/hud/core_resources.tscn")`, `QUICKBAR: PackedScene = preload("res://game/ui/hud/quickbar.tscn")`, `TIME_MODULE: PackedScene = preload("res://game/ui/hud/time_module.tscn")`

## Methods

- `test_content_rules_for_caps() -> void`
- `test_a_gauge_per_resource() -> void`
- `test_rubble_gauge_warns_near_the_cap_and_when_losing() -> void`
- `test_a_full_power_pool_stays_its_own_color() -> void`
- `test_uncapped_resources_show_no_gauge_or_cap() -> void`
- `test_quickbar_row_one_has_every_tool_in_key_order() -> void`
- `test_quickbar_selection_locks_and_prices() -> void`
- `test_time_module_shows_the_break_then_the_wave() -> void`

## Private methods

`_fill_color`, `_module`

## Uses

[BuildController](BuildController.md), [BuildingCatalog](BuildingCatalog.md), [CoreResources](CoreResources.md), [Quickbar](Quickbar.md), [QuickbarLayout](QuickbarLayout.md), [QuickbarSlot](QuickbarSlot.md), [ResourceCatalog](ResourceCatalog.md), [ResourceGauge](ResourceGauge.md), [RunState](RunState.md), [TimeModule](TimeModule.md), [UiContent](UiContent.md)
