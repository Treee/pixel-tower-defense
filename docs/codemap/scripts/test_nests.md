# test_nests

`test/unit/test_nests.gd` · extends `GutTest`

Nests (user, 2026-12-15): NestDirector's list, growth and rewards; waves streaming out of nests (WaveDirector.pick_nests) and the forecast naming them.

## Methods

- `test_a_run_starts_with_two_spread_out_nests() -> void`
- `test_destroying_a_nest_pays_essence_and_grows_new_ones() -> void`
- `test_a_new_nest_keeps_away_from_the_one_destroyed() -> void`
- `test_nests_never_pass_the_cap() -> void`
- `test_later_nests_are_tougher() -> void`
- `test_a_destroyed_bit_for_an_unplaced_nest_is_ignored() -> void`
- `test_waves_stream_out_of_standing_nests() -> void`
- `test_without_nests_waves_come_from_directions() -> void`
- `test_the_forecast_names_nests() -> void`
- `test_essence_builds_up_without_a_storage_track() -> void`
- `test_a_burrow_grown_later_waits_sealed_until_the_player_opens_it() -> void`

## Private methods

`_director`, `_place_all`

## Uses

[NestDirector](NestDirector.md), [ResourceCatalog](ResourceCatalog.md), [RunState](RunState.md), [UpgradeCatalog](UpgradeCatalog.md), [WaveDirector](WaveDirector.md), [WavePlan](WavePlan.md)
