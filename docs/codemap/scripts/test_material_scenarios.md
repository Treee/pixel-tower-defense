# test_material_scenarios

`test/scenarios/test_material_scenarios.gd` · extends [ScenarioTest](ScenarioTest.md)

The surface materials (phase 3, 2026-12-22; DESIGN.md "Phase 3 as built"): mud slows the horde, dry brush burns faster than grass, trunks block and burn and are dug like rock, lava burns what crosses it and takes no building, fire melts ice and snow, water cools lava.

## Constants

`RING_RADIUS: float = 45.0`, `SPAWN_AT: Vector2 = Vector2(80.0, 0.0)`

## Methods

- `test_mud_slows_the_horde() -> void`
- `test_brush_burns_faster_than_grass() -> void`
- `test_trunks_burn() -> void`
- `test_trunks_block_the_horde() -> void`
- `test_a_gun_digs_marked_trunks() -> void`
- `test_lava_burns_the_horde_crossing_it() -> void`
- `test_nothing_is_built_on_lava() -> void`
- `test_fire_melts_ice_and_snow() -> void`
- `test_water_cools_lava_into_rock() -> void`

## Private methods

`_paint_ring`, `_fill`, `_count`, `_area_at`, `_end_game`, `_arrival_through`

## Uses

[BuildingCatalog](BuildingCatalog.md), [BuildingLayout](BuildingLayout.md), [PixelMaterial](PixelMaterial.md), [ScenarioTest](ScenarioTest.md)
