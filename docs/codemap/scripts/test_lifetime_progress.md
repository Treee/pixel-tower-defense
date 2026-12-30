# test_lifetime_progress

`test/unit/test_lifetime_progress.gd` · extends `GutTest`

LifetimeProgress: kills, their worth and the multipliers kept apart, and a save that survives damage. Uses its own file, never the player's.

## Properties

- `progress: LifetimeProgress`

## Constants

`TEST_PATH: String = "user://test_lifetime.cfg"`, `DAMAGED_TEXT: String = "[totals\nkills=="`

## Methods

- `before_each() -> void`
- `after_all() -> void`
- `test_a_kill_adds_one_whatever_the_multipliers() -> void`
- `test_a_new_multiplier_only_counts_for_later_kills() -> void`
- `test_multipliers_are_read_by_source_and_together() -> void`
- `test_nothing_counts_while_not_recording() -> void`
- `test_totals_survive_a_restart() -> void`
- `test_a_damaged_save_falls_back_to_the_backup() -> void`
- `test_a_missing_save_falls_back_to_the_backup() -> void`
- `test_impossible_values_count_as_damaged() -> void`
- `test_saving_keeps_sections_it_does_not_know() -> void`
- `test_a_reset_starts_from_zero_and_keeps_the_old_save() -> void`
- `test_the_settings_ask_before_a_reset() -> void`
- `test_kills_and_milestones_earn_points_by_worth() -> void`
- `test_spending_points_lowers_no_total() -> void`
- `test_a_level_needs_its_points_and_a_track_ends() -> void`
- `test_the_worth_track_counts_for_later_kills_at_once() -> void`
- `test_levels_survive_a_restart() -> void`
- `test_impossible_levels_count_as_damaged() -> void`

## Private methods

`_open`, `_damage`, `_remove_files`

## Uses

[LifetimeProgress](LifetimeProgress.md), [MilestoneCatalog](MilestoneCatalog.md), [SettingsWindow](SettingsWindow.md), [TechCatalog](TechCatalog.md)
