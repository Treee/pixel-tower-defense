# test_noise

`test/unit/test_noise.gd` · extends `GutTest`

Noise (user, 2026-12-17; DESIGN.md "Stream, surges and noise"): NoiseMap spreads and fades; nests stream harder and bring surges early when stirred; dens grow restless and wake.

## Methods

- `test_noise_spreads_to_neighbours_and_keeps_its_total_until_it_fades() -> void`
- `test_noise_fades_by_half_life_and_never_leaves_the_map() -> void`
- `test_spreading_is_the_same_in_one_step_or_many() -> void`
- `test_stone_dampens_noise_so_it_runs_along_tunnels() -> void`
- `test_openness_is_read_from_the_solid_mask_a_few_rows_at_a_time() -> void`
- `test_overlay_image_is_one_pixel_per_cell() -> void`
- `test_a_nest_stirs_up_under_noise_and_calms_slower() -> void`
- `test_partial_noise_stirs_a_nest_part_way() -> void`
- `test_noise_makes_a_den_stir_then_wake() -> void`
- `test_a_den_calms_under_quiet_and_faint_noise_fills_slower() -> void`
- `test_with_noise_off_a_nest_streams_at_its_normal_rate() -> void`
- `test_with_noise_off_only_a_hit_or_a_building_wakes_a_den() -> void`
- `test_the_stream_splits_by_nest_rates() -> void`
- `test_a_stirred_nest_brings_the_surge_early_and_from_its_side() -> void`
- `test_hover_texts_leave_noise_out_when_it_is_off() -> void`
- `test_hover_texts_for_stirred_nests_and_restless_dens() -> void`

## Private methods

`_tunnel_map`, `_nests`, `_dens`, `_stream`

## Uses

[BuildingCatalog](BuildingCatalog.md), [DenDirector](DenDirector.md), [NestDirector](NestDirector.md), [NoiseLayer](NoiseLayer.md), [NoiseMap](NoiseMap.md), [PixelMaterial](PixelMaterial.md), [WaveDirector](WaveDirector.md), [WorldMasks](WorldMasks.md), [WorldText](WorldText.md)
