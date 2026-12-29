# EnemyVariant

`game/data/enemy_variant.gd` · extends `RefCounted`

One kind of enemy in a wave: a base body (EnemyCatalog kind) with a level, a size, an element and affixes, and how many of it come. WaveDirector rolls a wave's variants; the GPU gets them as a table (GpuWorld.set_variants) and each enemy stores only its variant's index.

## Properties

- `kind: int = EnemyCatalog.SWARM`
- `level: int = 1`: Difficulty level: what its rolls were made at (the wave number for now).
- `size: int = 1`: Body size in pixels (a square), at least the kind's base size.
- `element: int = ElementCatalog.NONE`
- `affixes: int = 0`: Affix bits (FAST, TOUGH).
- `count: int = 0`
- `still: bool = false`: Stands where it spawns and never moves (2026-12-16: targets for scenario tests and sandbox dummies). A sandbox spawn puts it exactly on the spot, not scattered round it (GPU flag VF_STILL).
- `essence: int = 0`: Essence it spills as shards when it dies (den bosses, user 2026-12-17; wave bosses, user 2026-12-22; GPU flag VF_ESSENCE, the amount in the record's ore drop field). 0 = none.
- `from_den: bool = false`: A den's boss (named "Den Boss"; DenDirector.boss_for), not a wave's.
- `big: bool = false`: A wave's big boss (named "Big Boss"; user 2026-12-22: every 25 waves), not a medium one.
- `fixed_hp: float = 0.0`: HP set outright, whatever the wave's HP scale (wave bosses, sized from WaveDirector's expected power curve; user 2026-12-22). 0 = from the kind, the HP scale and hp_multiplier.
- `fixed_speed: float = 0.0`: Pixels per second set outright (wave bosses, user 2026-12-22: slow, so they spend longer under fire). 0 = from the kind, affixes and size.

## Constants

- `FAST: int = 1`: Affix bits.
- `SAPPER: int = 4`: Heads for the nearest building and blows up against it (GPU flag VF_SAPPER).
- `BOSS: int = 8`: One huge enemy that crushes through rock and buildings (GPU flag VF_BOSS); see WaveDirector.
- `FAST_SPEED: float = 1.4`: Speed with the Fast affix.
- `TOUGH_HP: float = 1.5`: HP with the Tough affix.
- `MAX_SIZE: int = 5`: Largest body a normal enemy rolls (bosses go bigger).
- `BOSS_HP: float = 3.0`: A boss's HP on top of its body size, its speed, the most core damage it does, and its crush damage per second to buildings under it at wave HP scale 1 (for a 9 px boss; bigger bosses crush harder by size).

Also: `TOUGH: int = 2`, `AFFIX_NAMES: Dictionary[int, String] = {FAST: "Fast", TOUGH: "Tough", SAPPER: "Sapper"}`, `BOSS_SPEED: float = 0.7`, `BOSS_CORE_DAMAGE: int = 40`, `BOSS_CRUSH: float = 15.0`, `BOSS_BASE_SIZE: int = 9`

## Methods

- `_init(base_kind: int = EnemyCatalog.SWARM, how_many: int = 0) -> void`
- `has(affix: int) -> bool`
- `hp_multiplier() -> float`: How much tougher than a plain enemy of its kind: a bigger body (by area) and Tough.
- `max_hp(hp_scale: float) -> float`: HP of one, in a wave with *hp_scale*.
- `speed() -> float`: Pixels per second: Fast is quicker, bigger bodies are slower; a still one doesn't move.
- `worth(hp_scale: float) -> float`: Rubble one kill throws (before debris efficiency): grows with its HP.
- `ore_drop() -> float`: Chance a kill drops an ore bit.
- `bite(hp_scale: float) -> float`: Damage per second it bites into a building in its way, in a wave with *hp_scale*: bigger and Tough bodies bite harder; later waves bite harder, but slower than HP grows.
- `core_damage() -> int`
- `gpu_flags() -> int`: Flags for the GPU variant (VF_SAPPER, VF_BOSS, VF_STILL, VF_ESSENCE in common.glslinc).
- `color() -> Color`: Its body color: the kind's color tinted by its element.
- `resist() -> Vector4`: Damage taken per damage type (bludgeon, pierce, blast, area).
- `fire_damage() -> float`: Damage taken from standing in fire.
- `display_name() -> String`: Its name without numbers, e.g. "Fast Frost Multipixel" or "Boss".
- `label() -> String`: The forecast line, e.g. "12 Multipixel · Lv 4 · Frost · Fast · 3 px".
- `description() -> String`: Tooltip text: what its element and affixes mean.

## Private methods

`_name`

## Uses

[ElementCatalog](ElementCatalog.md), [EnemyCatalog](EnemyCatalog.md)

## Used by

[DenDirector](DenDirector.md), [GpuWorld](GpuWorld.md), [HordeLayer](HordeLayer.md), [Main](Main.md), [SpawnTools](SpawnTools.md), [WaveDirector](WaveDirector.md), [WavePlan](WavePlan.md), [WaveTile](WaveTile.md), [WorldText](WorldText.md)

## Tested by

[bench_bot_scenarios](bench_bot_scenarios.md), [ScenarioTest](ScenarioTest.md), [test_alerts](test_alerts.md), [test_boss_scenarios](test_boss_scenarios.md), [test_building_damage](test_building_damage.md), [test_cave_scenarios](test_cave_scenarios.md), [test_dens](test_dens.md), [test_grove_scenarios](test_grove_scenarios.md), [test_horde_cells](test_horde_cells.md), [test_horde_digger_scenarios](test_horde_digger_scenarios.md), [test_horde_flyer_scenarios](test_horde_flyer_scenarios.md), [test_horde_scenarios](test_horde_scenarios.md), [test_lifetime_scenarios](test_lifetime_scenarios.md), [test_pickup_scenarios](test_pickup_scenarios.md), [test_sandbox_tools](test_sandbox_tools.md), [test_sappers_bosses](test_sappers_bosses.md), [test_waves](test_waves.md), [test_world_probe](test_world_probe.md)
