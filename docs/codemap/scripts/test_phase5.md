# test_phase5

`test/unit/test_phase5.gd` · extends `GutTest`

Phase 5 of the UI: the quickbar's rows and layout, number keys by slot, the pipette, the minimap's mapping, and the statistics tables.

## Constants

`AT: Vector2 = Vector2(76, 64)`

## Methods

- `before_each() -> void`
- `test_default_layout_has_every_tool_in_order() -> void`
- `test_swap_and_rows() -> void`
- `test_layout_is_kept_by_name() -> void`
- `test_quickbar_drop_swap_clear_and_rows() -> void`
- `test_every_tool_can_be_put_on_the_quickbar() -> void`
- `test_slot_drag_data() -> void`
- `test_number_keys_pick_the_active_rows_slots() -> void`
- `test_pipette_picks_the_hovered_building() -> void`
- `test_minimap_maps_world_and_back() -> void`
- `test_wave_rows_newest_first() -> void`
- `test_economy_rows_list_sources_by_size() -> void`
- `test_network_stats_and_rows() -> void`

## Private methods

`_built`, `_key`, `_actions`

## Uses

[BuildCatalog](BuildCatalog.md), [BuildController](BuildController.md), [BuildingCatalog](BuildingCatalog.md), [Buildings](Buildings.md), [Minimap](Minimap.md), [PlayerActions](PlayerActions.md), [Quickbar](Quickbar.md), [QuickbarLayout](QuickbarLayout.md), [QuickbarSlot](QuickbarSlot.md), [RunState](RunState.md), [StatisticsText](StatisticsText.md), [UiContent](UiContent.md), [WaveLog](WaveLog.md), [WavePlan](WavePlan.md)
