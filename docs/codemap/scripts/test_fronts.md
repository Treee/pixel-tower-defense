# test_fronts

`test/unit/test_fronts.gd` · extends `GutTest`

Fronts (user, 2026-12-30, #80): FrontDirector finds a set number of spots on the map's edge, spread evenly and each with a way to the core; WaveDirector sends the flow from all of them, and every extra front adds enemies.

## Constants

`SIZE: int = 64`

## Methods

- `test_fronts_stand_on_the_edge_spread_evenly() -> void`
- `test_a_front_goes_where_there_is_a_way_to_the_core() -> void`
- `test_a_cut_off_edge_still_gets_its_front_farther_in() -> void`
- `test_two_fronts_never_share_a_spot() -> void`
- `test_it_waits_for_the_map_then_opens_its_fronts_once() -> void`
- `test_a_run_repeats_its_front() -> void`
- `test_a_closed_off_front_is_no_source_until_it_opens_again() -> void`
- `test_every_extra_front_adds_enemies() -> void`
- `test_the_forecast_names_every_front() -> void`
- `test_the_bot_faces_the_front_without_an_expedition() -> void`

## Private methods

`_field`, `_angle_of`, `_director`

## Uses

[BotPlayer](BotPlayer.md), [FrontDirector](FrontDirector.md), [GpuWorld](GpuWorld.md), [WaveDirector](WaveDirector.md), [WavePlan](WavePlan.md)
