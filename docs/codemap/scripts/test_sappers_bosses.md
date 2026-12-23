# test_sappers_bosses

`test/unit/test_sappers_bosses.gd` · extends `GutTest`

Sappers (an affix that sends ground enemies at buildings) and bosses (one huge enemy every few waves that crushes through rock and buildings).

## Methods

- `before_each() -> void`
- `test_a_boss_comes_every_ten_waves_and_grows() -> void`
- `test_a_boss_is_huge_but_its_core_hit_is_capped() -> void`
- `test_sappers_roll_late_and_never_fly() -> void`
- `test_the_gpu_variant_carries_sapper_and_boss_flags() -> void`
- `test_a_wave_boss_carries_essence_and_more_each_boss() -> void`

## Private methods

`_boss_of`

## Uses

[EnemyCatalog](EnemyCatalog.md), [EnemyVariant](EnemyVariant.md), [GpuWorld](GpuWorld.md), [WaveDirector](WaveDirector.md)
