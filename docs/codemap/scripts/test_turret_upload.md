# test_turret_upload

`test/unit/test_turret_upload.gd` · extends `GutTest`

How GpuWorld groups a tick's turret records and brush strokes, so a big base goes to the GPU in a few calls instead of one per building (2026-12-28).

## Methods

- `test_neighboring_slots_share_a_run() -> void`
- `test_no_changes_make_no_runs() -> void`
- `test_deliveries_go_into_the_new_record_and_the_rest_stay() -> void`
- `test_a_reused_slot_starts_from_an_empty_record() -> void`
- `test_strokes_batch_only_while_radius_and_material_stay_the_same() -> void`
- `test_strokes_past_one_tick_wait_for_the_next() -> void`

## Private methods

`_runs`

## Uses

[BuildingCatalog](BuildingCatalog.md), [ElementCatalog](ElementCatalog.md), [GpuWorld](GpuWorld.md)
