# test_progression_sim

`test/unit/test_progression_sim.gd` · extends `GutTest`

ProgressionSim: the model that paces the road to a billion kills.

## Methods

- `test_wave_curve_matches_the_wave_director() -> void`
- `test_settings_defaults_match_the_wave_director() -> void`
- `test_count_is_capped_without_overflow() -> void`
- `test_worth_and_hp_follow_the_tier() -> void`
- `test_smooth_hp_meets_the_stepped_hp_on_tier_boundaries() -> void`
- `test_calibration_puts_the_empty_tree_wall_at_the_target() -> void`
- `test_more_damage_never_makes_a_run_shallower() -> void`
- `test_spending_buys_the_cheapest_level_first() -> void`
- `test_a_ring_caps_levels_and_banks_the_rest_until_an_ascension() -> void`
- `test_ascensions_open_at_their_kills_and_spike_damage_and_worth() -> void`
- `test_a_campaign_ascends_once_per_restart_in_order() -> void`
- `test_holding_at_the_wall_ends_runs_only_by_ascending() -> void`
- `test_the_default_preset_loads() -> void`
- `test_start_track_waits_for_a_best_wave_to_skip_to() -> void`
- `test_ladder_is_ten_a_decade_then_ten_blocks() -> void`
- `test_a_campaign_reaches_the_goal_with_rising_hours() -> void`
- `test_short_numbers() -> void`

## Private methods

`_sim`

## Uses

[ProgressionSettings](ProgressionSettings.md), [ProgressionSim](ProgressionSim.md), [WaveDirector](WaveDirector.md), [WavePlan](WavePlan.md)
