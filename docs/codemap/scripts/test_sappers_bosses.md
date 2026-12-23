# test_sappers_bosses

`test/unit/test_sappers_bosses.gd` · extends `GutTest`

Sappers (an affix that sends ground enemies at buildings) and bosses (one huge enemy every few waves that crushes through rock and buildings).

## Methods

- `before_each() -> void`
- `test_the_boss_ladder_brings_medium_bosses_and_a_big_one_every_25_waves() -> void`
- `test_bosses_walk_slowly_at_their_set_speeds() -> void`
- `test_boss_hp_follows_the_expected_power_curve_not_the_wave() -> void`
- `test_a_boss_is_huge_but_its_core_hit_is_capped() -> void`
- `test_sappers_roll_late_and_never_fly() -> void`
- `test_the_gpu_variant_carries_sapper_and_boss_flags() -> void`
- `test_a_wave_boss_carries_essence_and_more_each_boss() -> void`

## Private methods

`_boss_of`

## Uses

[EnemyCatalog](EnemyCatalog.md), [EnemyVariant](EnemyVariant.md), [GpuWorld](GpuWorld.md), [WaveDirector](WaveDirector.md)
