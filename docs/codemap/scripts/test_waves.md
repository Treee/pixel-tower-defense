# test_waves

`test/unit/test_waves.gd` · extends `GutTest`

WaveDirector's plans (the forecast), WavePlan totals and the per-wave WaveLog.

## Properties

- `director: WaveDirector`

## Methods

- `before_each() -> void`
- `test_plain_counts_add_up_to_the_curve() -> void`
- `test_first_wave_is_base_strength() -> void`
- `test_total_hp_speeds_up() -> void`
- `test_growth_is_unchanged_early_then_eases_toward_the_late_rate() -> void`
- `test_new_kinds_join_on_their_wave() -> void`
- `test_first_ten_waves_bring_only_standard_enemies() -> void`
- `test_with_multipixels_off_only_bosses_are_bigger_than_a_pixel() -> void`
- `test_plan_is_the_same_every_time() -> void`
- `test_wave_plan_totals() -> void`
- `test_expected_ore_sums_drop_chances_and_caps_at_one() -> void`
- `test_log_tracks_one_wave() -> void`
- `test_log_economy_runs_until_the_next_wave() -> void`
- `test_log_shows_the_bases_dps_against_the_expected_curve() -> void`
- `test_log_samples_supply_during_the_fight_only() -> void`
- `test_log_measures_ammo_burn_and_rubble_sources() -> void`
- `test_kill_drops_grow_with_wave_toughness() -> void`
- `test_early_waves_are_plain() -> void`
- `test_variants_are_the_same_every_time_for_a_run() -> void`
- `test_late_waves_roll_elements_and_stay_near_the_curve() -> void`
- `test_tougher_variants_come_in_fewer_and_are_worth_more() -> void`
- `test_elements_resist_one_type_and_are_weak_to_another() -> void`
- `test_early_waves_come_from_one_site_later_ones_from_up_to_max_sites() -> void`
- `test_a_waves_sites_are_spread_apart_and_the_same_each_time() -> void`
- `test_sites_are_named_by_compass_direction() -> void`
- `test_bigger_waves_get_more_time() -> void`
- `test_sealed_stream_levels_rise_but_nothing_spawns() -> void`
- `test_opening_a_pocket_after_a_sealed_level_pours_out_a_surge() -> void`
- `test_the_flow_goes_through_its_points_and_never_jumps() -> void`
- `test_the_flow_brings_about_the_agreed_totals() -> void`
- `test_a_stream_brings_the_flow_early_and_smoothly() -> void`
- `test_a_stream_plan_shows_the_flows_numbers() -> void`
- `test_a_head_start_begins_further_along_the_flow() -> void`
- `test_opening_in_the_first_sealed_level_brings_no_surge() -> void`
- `test_no_surge_runs_during_a_boss_level() -> void`
- `test_a_living_wave_boss_holds_surges_at_most_boss_hold_seconds() -> void`
- `test_surges_grow_with_the_wave_and_with_kills_that_level_off() -> void`
- `test_surge_size_stops_at_its_cap() -> void`

## Private methods

`_plain`, `_run_stream`, `_count_spawned`, `_sealed_stream`

## Uses

[BuildingCatalog](BuildingCatalog.md), [ElementCatalog](ElementCatalog.md), [EnemyCatalog](EnemyCatalog.md), [EnemyVariant](EnemyVariant.md), [GpuWorld](GpuWorld.md), [ResourceCatalog](ResourceCatalog.md), [WaveDirector](WaveDirector.md), [WaveLog](WaveLog.md), [WavePlan](WavePlan.md)
