# test_dens

`test/unit/test_dens.gd` · extends `GutTest`

Dens (user, 2026-12-15): placement requests, waking by nearby buildings, the ramp of the horde pouring out, waiting for a free horde group, emptying, the den boss (user, 2026-12-17) and crumbling.

## Methods

- `test_a_run_starts_with_dens_spread_round_the_map() -> void`
- `test_each_den_rolls_its_own_composition() -> void`
- `test_a_building_nearby_wakes_a_den() -> void`
- `test_a_den_placed_next_to_a_building_wakes_at_once() -> void`
- `test_a_hit_wakes_a_den_with_nothing_built_near() -> void`
- `test_the_horde_follows_the_wave() -> void`
- `test_a_horde_brings_only_what_its_wave_allows() -> void`
- `test_with_multipixels_off_a_horde_is_single_pixels() -> void`
- `test_pouring_eases_in_to_the_max_then_empties() -> void`
- `test_a_fifth_den_waits_for_a_free_group() -> void`
- `test_an_empty_den_crumbles_after_its_boss_is_out() -> void`
- `test_the_boss_is_a_share_of_its_horde_in_its_main_kind() -> void`

## Private methods

`_director`, `_place`

## Uses

[BuildingCatalog](BuildingCatalog.md), [DenDirector](DenDirector.md), [ElementCatalog](ElementCatalog.md), [EnemyCatalog](EnemyCatalog.md), [EnemyVariant](EnemyVariant.md), [GpuWorld](GpuWorld.md), [WaveDirector](WaveDirector.md)
