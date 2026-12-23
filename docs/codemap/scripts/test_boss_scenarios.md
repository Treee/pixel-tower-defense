# test_boss_scenarios

`test/scenarios/test_boss_scenarios.gd` · extends [ScenarioTest](ScenarioTest.md)

Boss ends (2026-12-23): the GPU says when a boss dies or reaches the core, and with how much HP (GpuWorld.boss_ended, for the wave log), and which variant slots hold a living boss (GpuWorld.wave_boss_alive: the wave director holds surges while one lives).

## Methods

- `test_a_boss_reaching_the_core_reports_its_hp_left() -> void`
- `test_a_slow_boss_keeps_its_record_when_later_waves_load() -> void`
- `test_a_killed_boss_reports_a_kill() -> void`

## Private methods

`_on_boss_ended`, `_plain_boss`

## Uses

[BuildingCatalog](BuildingCatalog.md), [BuildingLayout](BuildingLayout.md), [ElementCatalog](ElementCatalog.md), [EnemyCatalog](EnemyCatalog.md), [EnemyVariant](EnemyVariant.md), [GpuWorld](GpuWorld.md), [ScenarioTest](ScenarioTest.md)
