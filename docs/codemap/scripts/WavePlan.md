# WavePlan

`game/wave_plan.gd` · extends `RefCounted`

Exactly what one wave spawns: its enemy variants (base kind, level, size, element, affixes, count) and how much tougher than at wave 1 they are. WaveDirector makes one ahead of time, so the HUD can show it as a forecast before the wave arrives.

## Properties

- `wave: int = 0`
- `counts: Array[int] = []`: Enemies per EnemyCatalog kind (the sum of the variants of each kind).
- `hp_scale: float = 1.0`: Multiplies every enemy's base HP (EnemyCatalog.MAX_HP).
- `variants: Array[EnemyVariant] = []`: What spawns; each enemy belongs to one of these (its index is the enemy's variant).
- `sites: PackedFloat32Array = PackedFloat32Array([0.0])`: Where the wave comes from: directions from the core, in radians (0 east, PI / 2 south, as on screen). Enemies spawn in the land outside the cocoon in these directions, on ground no building sees; they split evenly between them.
- `site_nests: PackedInt32Array = PackedInt32Array()`: The nest slot each site streams out of (NestDirector); empty when the wave comes from bare directions (no nests on the map).
- `from_fronts: bool = false`: The sites are fronts on the map's edge (FrontDirector) rather than nests.

## Constants

- `MAX_VARIANTS: int = 10`: Most variants in one wave (the GPU table holds two waves' worth: GpuWorld.VARIANTS_PER_WAVE).

Also: `DIRECTION_NAMES: PackedStringArray`

## Methods

- `_init(wave_number: int = 0, kind_counts: Array[int] = [], scale: float = 1.0) -> void`: A plan of plain enemies: one variant per kind with a count.
- `set_variants(list: Array[EnemyVariant]) -> void`: Replaces the variants (at most MAX_VARIANTS) and recounts the enemies per kind.
- `static direction_name(angle: float) -> String`: The compass name of direction *angle* (radians, y down as on screen).
- `sites_text() -> String`: The forecast line for the sites: "From the north and south-east", or with nests (burrows to the player) "From the north and south-east burrows".
- `total_count() -> int`
- `hp_of(kind: int) -> float`: HP of one plain enemy of *kind* in this wave.
- `total_hp() -> float`: All the HP the wave brings: what the defense has to chew through.
- `salvage_of(kind: int) -> int`: Rubble one plain kill of *kind* is worth in this wave (before debris efficiency).
- `total_salvage() -> int`: Rubble the whole wave is worth if every enemy is killed (before debris efficiency).
- `expected_ore(scale: float = 1.0) -> float`: Ore the whole wave drops on average if every enemy is killed (*scale* multiplies the drop chances, as GpuWorld.ore_drop_scale does).
- `worst_core_damage() -> int`: Core damage if every enemy got through.

## Uses

[EnemyCatalog](EnemyCatalog.md), [EnemyVariant](EnemyVariant.md)

## Used by

[BotPlayer](BotPlayer.md), [Hud](Hud.md), [Main](Main.md), [WaveCarousel](WaveCarousel.md), [WaveDirector](WaveDirector.md), [WaveLog](WaveLog.md), [WaveTile](WaveTile.md)

## Tested by

[test_alerts](test_alerts.md), [test_fronts](test_fronts.md), [test_nests](test_nests.md), [test_phase5](test_phase5.md), [test_progression_sim](test_progression_sim.md), [test_tech_tree](test_tech_tree.md), [test_waves](test_waves.md)
