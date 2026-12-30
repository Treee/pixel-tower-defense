# EnemyCatalog

`game/data/enemy_catalog.gd` · extends `RefCounted`

Enemy kinds (base bodies) and their base numbers. Each wave's enemies are variants of these (EnemyVariant: size, element, affixes), uploaded to the GPU as a table (GpuWorld.set_variants); the GPU keeps only a fallback table of plain kinds for the perf scene.

## Constants

- `MAX_HP: Array[float] = [1.0, 3.0, 8.0, 2.0]`: HP at wave 1, before the wave's HP scale.
- `SIZES: Array[int] = [1, 2, 3, 2]`: Body size in pixels (a square).
- `SPEEDS: Array[float] = [40.0, 28.0, 14.0, 32.0]`: Pixels per second at agent speed scale 1.
- `CORE_DAMAGE: Array[int] = [1, 2, 5, 2]`: Damage to the core when one gets there.
- `SALVAGE: Array[float] = [1.0, 3.0, 8.0, 2.0]`: Rubble a kill is worth at wave 1 (thrown onto the ground for transmitters to pick up); it grows with the wave's HP scale (see WavePlan.salvage_of).
- `ORE_DROP: Array[float] = [0.05, 0.15, 0.4, 0.1]`: Chance that a kill also drops one ore bit on the ground (mirrored in agents.glsl as ORE_DROP). Kills by any means count, but not enemies that reach the core.
- `BITE: Array[float] = [0.5, 1.5, 4.0, 0.0]`: Damage per second to a building a ground enemy is pressed against, at wave 1 (it grows with the square root of the wave's HP scale; see EnemyVariant.bite). Flyers fly over buildings.

Also: `SWARM: int = 0`, `MULTIPIXEL: int = 1`, `DIGGER: int = 2`, `FLYER: int = 3`, `NAMES: Array[String] = ["Swarm", "Multipixel", "Digger", "Flyer"]`, `COLORS: Array[Color]`, `DESCRIPTIONS: Array[String]`

## Methods

- `static count() -> int`

## Used by

[DenDirector](DenDirector.md), [EnemyVariant](EnemyVariant.md), [GpuWorld](GpuWorld.md), [HordeLayer](HordeLayer.md), [SpawnTools](SpawnTools.md), [unit_scale](unit_scale.md), [WaveDirector](WaveDirector.md), [WaveLog](WaveLog.md), [WavePlan](WavePlan.md)

## Tested by

[bench_scale_scenarios](bench_scale_scenarios.md), [ScenarioTest](ScenarioTest.md), [test_alerts](test_alerts.md), [test_beam_scenarios](test_beam_scenarios.md), [test_boss_scenarios](test_boss_scenarios.md), [test_building_damage](test_building_damage.md), [test_cave_scenarios](test_cave_scenarios.md), [test_chip_scenarios](test_chip_scenarios.md), [test_dens](test_dens.md), [test_dig_scenarios](test_dig_scenarios.md), [test_grove_scenarios](test_grove_scenarios.md), [test_horde_cells](test_horde_cells.md), [test_horde_digger_scenarios](test_horde_digger_scenarios.md), [test_horde_flyer_scenarios](test_horde_flyer_scenarios.md), [test_horde_scenarios](test_horde_scenarios.md), [test_lifetime_scenarios](test_lifetime_scenarios.md), [test_perf_scenarios](test_perf_scenarios.md), [test_power_scenarios](test_power_scenarios.md), [test_refinery_scenarios](test_refinery_scenarios.md), [test_sandbox_tools](test_sandbox_tools.md), [test_sappers_bosses](test_sappers_bosses.md), [test_status_scenarios](test_status_scenarios.md), [test_surface_scenarios](test_surface_scenarios.md), [test_target_scenarios](test_target_scenarios.md), [test_waves](test_waves.md), [test_world_probe](test_world_probe.md)
