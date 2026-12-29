# test_building_layout

`test/unit/test_building_layout.gd` · extends `GutTest`

## Properties

- `layout: BuildingLayout`

## Methods

- `before_each() -> void`
- `test_add_returns_increasing_slots() -> void`
- `test_removed_slot_is_reused() -> void`
- `test_every_freed_slot_is_reused_before_a_new_one() -> void`
- `test_can_place_respects_core_and_spacing() -> void`
- `test_bodies_need_a_one_pixel_gap() -> void`
- `test_can_place_ignores_given_slots() -> void`
- `test_group_move_checks_others_but_not_itself() -> void`
- `test_slot_at_and_rect_selection() -> void`
- `test_blueprint_is_built_once_its_cost_arrives() -> void`
- `test_reused_slot_starts_as_a_fresh_blueprint() -> void`
- `test_spacing_and_lookups_follow_moves_and_removals() -> void`
- `test_rock_mask_covers_the_whole_body() -> void`
- `test_spacing_mask_agrees_with_the_slow_check() -> void`
- `test_full_layout_refuses_new_buildings_until_a_slot_frees() -> void`
- `test_no_limit_by_default() -> void`
- `test_slots_in_rect_finds_the_same_as_a_scan_lowest_first() -> void`

## Uses

[BuildingCatalog](BuildingCatalog.md), [BuildingLayout](BuildingLayout.md), [PixelMaterial](PixelMaterial.md), [WorldMasks](WorldMasks.md)
