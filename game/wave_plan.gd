class_name WavePlan
extends RefCounted
## Exactly what one wave spawns: its enemy variants (base kind, level, size, element, affixes,
## count) and how much tougher than at wave 1 they are. WaveDirector makes one ahead of time,
## so the HUD can show it as a forecast before the wave arrives.

## Most variants in one wave (the GPU table holds two waves' worth: GpuWorld.VARIANTS_PER_WAVE).
const MAX_VARIANTS: int = 10

var wave: int = 0
## Enemies per EnemyCatalog kind (the sum of the variants of each kind).
var counts: Array[int] = []
## Multiplies every enemy's base HP (EnemyCatalog.MAX_HP).
var hp_scale: float = 1.0
## What spawns; each enemy belongs to one of these (its index is the enemy's variant).
var variants: Array[EnemyVariant] = []
## Where the wave comes from: directions from the core, in radians (0 east, PI / 2 south, as on
## screen). Enemies spawn in the land outside the cocoon in these directions, on ground no
## building sees; they split evenly between them.
var sites: PackedFloat32Array = PackedFloat32Array([0.0])
## The nest slot each site streams out of (NestDirector); empty when the wave comes from bare
## directions (no nests on the map).
var site_nests: PackedInt32Array = PackedInt32Array()
## The sites are fronts on the map's edge (FrontDirector) rather than nests.
var from_fronts: bool = false

const DIRECTION_NAMES: PackedStringArray = ["east", "south-east", "south", "south-west", "west",
	"north-west", "north", "north-east"]


## A plan of plain enemies: one variant per kind with a count.
func _init(wave_number: int = 0, kind_counts: Array[int] = [], scale: float = 1.0) -> void:
	wave = wave_number
	hp_scale = scale
	var plain: Array[EnemyVariant] = []
	for kind: int in mini(kind_counts.size(), EnemyCatalog.count()):
		if kind_counts[kind] > 0:
			var variant: EnemyVariant = EnemyVariant.new(kind, kind_counts[kind])
			variant.level = wave_number
			plain.append(variant)
	set_variants(plain)


## Replaces the variants (at most MAX_VARIANTS) and recounts the enemies per kind.
func set_variants(list: Array[EnemyVariant]) -> void:
	variants = list.slice(0, MAX_VARIANTS)
	counts.clear()
	counts.resize(EnemyCatalog.count())
	counts.fill(0)
	for variant: EnemyVariant in variants:
		counts[variant.kind] += variant.count


## The compass name of direction [param angle] (radians, y down as on screen).
static func direction_name(angle: float) -> String:
	var eighth: int = posmod(roundi(angle / (PI / 4.0)), 8)
	return DIRECTION_NAMES[eighth]


## The forecast line for the sites: "From the north and south-east", or with nests (burrows to the
## player) "From the north and south-east burrows".
func sites_text() -> String:
	var names: PackedStringArray = []
	for angle: float in sites:
		names.append(direction_name(angle))
	var tail: String = ""
	if not site_nests.is_empty() and not from_fronts:
		tail = " burrow" if names.size() == 1 else " burrows"
	if names.size() <= 1:
		return "From the %s%s" % [names[0] if names.size() == 1 else "edges", tail]
	var last: String = names[names.size() - 1]
	names.resize(names.size() - 1)
	return "From the %s and %s%s" % [", ".join(names), last, tail]


func total_count() -> int:
	var total: int = 0
	for amount: int in counts:
		total += amount
	return total


## HP of one plain enemy of [param kind] in this wave.
func hp_of(kind: int) -> float:
	return EnemyCatalog.MAX_HP[kind] * hp_scale


## All the HP the wave brings: what the defense has to chew through.
func total_hp() -> float:
	var total: float = 0.0
	for variant: EnemyVariant in variants:
		total += variant.count * variant.max_hp(hp_scale)
	return total


## Rubble one plain kill of [param kind] is worth in this wave (before debris efficiency).
func salvage_of(kind: int) -> int:
	return floori(EnemyCatalog.SALVAGE[kind] * hp_scale + 0.5)


## Rubble the whole wave is worth if every enemy is killed (before debris efficiency).
func total_salvage() -> int:
	var total: float = 0.0
	for variant: EnemyVariant in variants:
		total += variant.count * variant.worth(hp_scale)
	return roundi(total)


## Ore the whole wave drops on average if every enemy is killed ([param scale] multiplies
## the drop chances, as GpuWorld.ore_drop_scale does).
func expected_ore(scale: float = 1.0) -> float:
	var total: float = 0.0
	for variant: EnemyVariant in variants:
		total += variant.count * minf(variant.ore_drop() * scale, 1.0)
	return total


## Core damage if every enemy got through.
func worst_core_damage() -> int:
	var total: int = 0
	for variant: EnemyVariant in variants:
		total += variant.count * variant.core_damage()
	return total
