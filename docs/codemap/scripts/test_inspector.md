# test_inspector

`test/unit/test_inspector.gd` · extends `GutTest`

Phase 3 of the UI: the structured building snapshot (BuildingInfo) the inspector and tooltips are composed from, the selection summary, the inspector's words, and the build controller's placement reasons, narrowing and relocation.

## Constants

`AT: Vector2 = Vector2(76, 64)`

## Methods

- `before_each() -> void`
- `test_a_blueprint_reports_its_progress() -> void`
- `test_a_built_turret_has_ammo_combat_and_levels() -> void`
- `test_combat_upgrades_reach_the_snapshot() -> void`
- `test_a_transmitter_has_a_pickup_store() -> void`
- `test_the_core_is_a_relay_with_overdrive_and_a_build_rate() -> void`
- `test_a_sold_building_has_no_snapshot() -> void`
- `test_selection_summary_counts_kinds_and_trouble() -> void`
- `test_placement_text_shows_partial_affordability() -> void`
- `test_placement_inside_a_den_wake_radius_warns() -> void`
- `test_den_circles_show_near_dens_and_mark_the_ones_a_ghost_wakes() -> void`
- `test_a_refused_spot_still_shows_the_price() -> void`
- `test_move_text_is_free_or_explains_the_refusal() -> void`
- `test_controller_explains_refused_spots_and_narrows() -> void`

## Private methods

`_built`, `_actions`

## Uses

[BuildController](BuildController.md), [BuildingCatalog](BuildingCatalog.md), [BuildingInfo](BuildingInfo.md), [Buildings](Buildings.md), [InspectorText](InspectorText.md), [Network](Network.md), [PlayerActions](PlayerActions.md), [RunState](RunState.md), [SelectionSummary](SelectionSummary.md), [UpgradeCatalog](UpgradeCatalog.md)
