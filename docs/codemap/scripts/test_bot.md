# test_bot

`test/unit/test_bot.gd` · extends `GutTest`

The bot player (user, 2026-12-15): fronts from the activity map, and what it builds and buys on a small made-up map (a hollow with one tunnel going east).

## Properties

- `state: RunState`
- `buildings: Buildings`
- `bot: BotPlayer`
- `actions: PlayerActions`
- `activity: ActivityMap`
- `drops: ActivityMap`

## Constants

`SIZE: int = 128`, `CORE_AT: Vector2 = Vector2(64, 64)`, `HOLLOW: float = 30.0`

## Methods

- `before_each() -> void`
- `after_each() -> void`
- `test_with_no_fighting_yet_it_rings_the_core_with_guns() -> void`
- `test_the_hottest_fighting_becomes_its_front() -> void`
- `test_it_chains_transmitters_then_packs_turrets_at_the_mouth() -> void`
- `test_a_drifting_front_reuses_the_transmitters_already_standing() -> void`
- `test_it_waits_for_construction_and_saves_for_a_generator() -> void`
- `test_starved_turrets_get_a_generator_only_when_the_pool_runs_low() -> void`
- `test_generators_stay_behind_the_core() -> void`
- `test_a_blueprint_waiting_with_power_gets_a_transmitter_by_it() -> void`
- `test_supply_grows_with_the_turrets_before_any_go_empty() -> void`
- `test_a_spare_transmitter_moves_instead_of_a_new_one() -> void`
- `test_transmitters_reach_the_drops_without_piling_up() -> void`
- `test_with_terrain_it_builds_into_fog_but_not_onto_rock() -> void`
- `test_it_builds_nothing_that_would_wake_a_den() -> void`
- `test_a_far_off_pile_does_not_block_the_near_ones() -> void`
- `test_shut_down_sends_nothing() -> void`
- `test_a_transmitter_goes_to_the_drops_once_turrets_stand() -> void`
- `test_it_spends_ore_on_unlocks_first() -> void`
- `test_it_waits_without_sight() -> void`
- `test_it_mines_the_rim_for_ore_away_from_the_front() -> void`
- `test_off_the_cave_map_a_miner_goes_to_the_nearest_rock() -> void`
- `test_a_short_bot_builds_its_first_miner_before_more_front_turrets() -> void`
- `test_it_rings_the_core_on_every_side_against_diggers_and_flyers() -> void`
- `test_an_expedition_heads_out_the_tunnel_toward_the_nest() -> void`
- `test_a_full_front_lines_the_tunnel_walls_and_keeps_the_middle_open() -> void`
- `test_the_expedition_never_grows_from_a_miners_pocket() -> void`
- `test_profiles_change_how_it_plays() -> void`
- `test_it_buys_storage_near_the_cap_and_any_track_once_its_lists_run_out() -> void`
- `test_a_search_with_no_room_is_remembered_until_ground_comes_free() -> void`
- `test_while_sealed_it_digs_only_to_burrows() -> void`
- `test_prospecting_picks_the_nearest_den_or_sealed_burrow() -> void`
- `test_an_awake_den_stays_the_target_until_it_is_empty() -> void`
- `test_a_target_it_gave_up_on_is_skipped() -> void`

## Private methods

`_fight_east`, `_drops_east`, `_picture`, `_count_kind`, `_picked_up`, `_think_and_list`, `_prospect_world`

## Uses

[ActivityMap](ActivityMap.md), [BotPlayer](BotPlayer.md), [BuildingCatalog](BuildingCatalog.md), [BuildingLayout](BuildingLayout.md), [Buildings](Buildings.md), [PixelMaterial](PixelMaterial.md), [PlayerActions](PlayerActions.md), [ResourceCatalog](ResourceCatalog.md), [RunState](RunState.md), [UpgradeCatalog](UpgradeCatalog.md), [WorldMasks](WorldMasks.md)
