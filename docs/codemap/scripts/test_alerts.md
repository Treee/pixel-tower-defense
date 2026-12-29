# test_alerts

`test/unit/test_alerts.gd` · extends `GutTest`

Phase 4 of the UI: the wave carousel's tile states, the alert board, the exception markers' clustering and edge arrows, and the building problems they are fed from.

## Constants

`AT: Vector2 = Vector2(76, 64)`

## Methods

- `before_each() -> void`
- `test_tile_states_around_the_current_wave() -> void`
- `test_in_a_break_the_coming_wave_is_next() -> void`
- `test_tiles_before_the_focus() -> void`
- `test_the_boss_is_shown_first_then_by_count() -> void`
- `test_a_wave_record_keeps_its_plan() -> void`
- `test_problems_group_by_kind() -> void`
- `test_events_merge_by_id_and_expire() -> void`
- `test_events_come_before_problems() -> void`
- `test_close_markers_merge_with_the_most_urgent_problem() -> void`
- `test_edge_arrows_sit_inside_the_screen_toward_the_target() -> void`
- `test_a_healthy_built_gun_has_no_problem() -> void`
- `test_an_empty_gun_is_reported_only_after_a_grace() -> void`
- `test_a_building_out_of_every_transmitters_reach_is_no_trouble() -> void`
- `test_every_problem_has_a_name_picture_and_urgency() -> void`
- `test_an_unpaid_ruin_is_the_most_urgent() -> void`

## Private methods

`_built_gun`

## Uses

[AlertBoard](AlertBoard.md), [BuildingCatalog](BuildingCatalog.md), [BuildingInfo](BuildingInfo.md), [Buildings](Buildings.md), [EnemyCatalog](EnemyCatalog.md), [EnemyVariant](EnemyVariant.md), [ExceptionOverlay](ExceptionOverlay.md), [ResourceCatalog](ResourceCatalog.md), [RunState](RunState.md), [UiIcons](UiIcons.md), [WaveCarousel](WaveCarousel.md), [WaveLog](WaveLog.md), [WavePlan](WavePlan.md), [WaveTile](WaveTile.md)
