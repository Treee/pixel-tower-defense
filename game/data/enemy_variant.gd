class_name EnemyVariant
extends RefCounted
## One kind of enemy in a wave: a base body (EnemyCatalog kind) with a level, a size, an element
## and affixes, and how many of it come. WaveDirector rolls a wave's variants; the GPU gets
## them as a table (GpuWorld.set_variants) and each enemy stores only its variant's index.

## Affix bits.
const FAST: int = 1
const TOUGH: int = 2
## Heads for the nearest building and blows up against it (GPU flag VF_SAPPER).
const SAPPER: int = 4
## One huge enemy that crushes through rock and buildings (GPU flag VF_BOSS); see WaveDirector.
const BOSS: int = 8
const AFFIX_NAMES: Dictionary[int, String] = {FAST: "Fast", TOUGH: "Tough", SAPPER: "Sapper"}
## Speed with the Fast affix.
const FAST_SPEED: float = 1.4
## HP with the Tough affix.
const TOUGH_HP: float = 1.5
## Largest body a normal enemy rolls (bosses go bigger).
const MAX_SIZE: int = 5
## A boss's HP on top of its body size, its speed, the most core damage it does, and its crush
## damage per second to buildings under it at wave HP scale 1 (for a 9 px boss; bigger bosses
## crush harder by size).
const BOSS_HP: float = 3.0
const BOSS_SPEED: float = 0.7
const BOSS_CORE_DAMAGE: int = 40
const BOSS_CRUSH: float = 15.0
const BOSS_BASE_SIZE: int = 9

var kind: int = EnemyCatalog.SWARM
## Difficulty level: what its rolls were made at (the wave number for now).
var level: int = 1
## Body size in pixels (a square), at least the kind's base size.
var size: int = 1
var element: int = ElementCatalog.NONE
## Affix bits (FAST, TOUGH).
var affixes: int = 0
var count: int = 0
## Stands where it spawns and never moves (2026-12-16: targets for scenario tests and sandbox
## dummies). A sandbox spawn puts it exactly on the spot, not scattered round it (GPU flag
## VF_STILL).
var still: bool = false
## Essence it spills as shards when it dies (den bosses, user 2026-12-17; wave bosses, user
## 2026-12-22; GPU flag VF_ESSENCE, the amount in the record's ore drop field). 0 = none.
var essence: int = 0
## A den's boss (named "Den Boss"; DenDirector.boss_for), not a wave's.
var from_den: bool = false
## A wave's big boss (named "Big Boss"; user 2026-12-22: every 25 waves), not a medium one.
var big: bool = false
## HP set outright, whatever the wave's HP scale (wave bosses, sized from WaveDirector's expected
## power curve; user 2026-12-22). 0 = from the kind, the HP scale and hp_multiplier.
var fixed_hp: float = 0.0
## Pixels per second set outright (wave bosses, user 2026-12-22: slow, so they spend longer under
## fire). 0 = from the kind, affixes and size.
var fixed_speed: float = 0.0


func _init(base_kind: int = EnemyCatalog.SWARM, how_many: int = 0) -> void:
	kind = base_kind
	size = EnemyCatalog.SIZES[base_kind]
	count = how_many


func has(affix: int) -> bool:
	return (affixes & affix) != 0


## How much tougher than a plain enemy of its kind: a bigger body (by area) and Tough.
func hp_multiplier() -> float:
	var grown: float = float(size) / EnemyCatalog.SIZES[kind]
	return grown * grown * (TOUGH_HP if has(TOUGH) else 1.0) * (BOSS_HP if has(BOSS) else 1.0)


## HP of one, in a wave with [param hp_scale].
func max_hp(hp_scale: float) -> float:
	if fixed_hp > 0.0:
		return fixed_hp
	return EnemyCatalog.MAX_HP[kind] * hp_scale * hp_multiplier()


## Pixels per second: Fast is quicker, bigger bodies are slower; a still one doesn't move.
func speed() -> float:
	if still:
		return 0.0
	if fixed_speed > 0.0:
		return fixed_speed
	var grown: float = float(size) / EnemyCatalog.SIZES[kind]
	return EnemyCatalog.SPEEDS[kind] * (FAST_SPEED if has(FAST) else 1.0) * (BOSS_SPEED if has(BOSS) else 1.0) / sqrt(grown)


## Rubble one kill throws (before debris efficiency): grows with its HP.
func worth(hp_scale: float) -> float:
	return EnemyCatalog.SALVAGE[kind] * hp_scale * hp_multiplier()


## Chance a kill drops an ore bit.
func ore_drop() -> float:
	return minf(EnemyCatalog.ORE_DROP[kind] * hp_multiplier(), 1.0)


## Damage per second it bites into a building in its way, in a wave with [param hp_scale]:
## bigger and Tough bodies bite harder; later waves bite harder, but slower than HP grows.
func bite(hp_scale: float) -> float:
	if has(BOSS):
		return BOSS_CRUSH * sqrt(hp_scale) * size / BOSS_BASE_SIZE
	return EnemyCatalog.BITE[kind] * sqrt(hp_scale) * hp_multiplier()


func core_damage() -> int:
	var damage: int = maxi(roundi(EnemyCatalog.CORE_DAMAGE[kind] * hp_multiplier()), 1)
	return mini(damage, BOSS_CORE_DAMAGE) if has(BOSS) else damage


## Flags for the GPU variant (VF_SAPPER, VF_BOSS, VF_STILL, VF_ESSENCE in common.glslinc).
func gpu_flags() -> int:
	return (1 if has(SAPPER) else 0) | (2 if has(BOSS) else 0) | (64 if still else 0) | (128 if essence > 0 else 0)


## Its body color: the kind's color tinted by its element.
func color() -> Color:
	if element == ElementCatalog.NONE:
		return EnemyCatalog.COLORS[kind]
	return EnemyCatalog.COLORS[kind].lerp(ElementCatalog.COLORS[element], 0.65)


## Damage taken per damage type (bludgeon, pierce, blast, area).
func resist() -> Vector4:
	return ElementCatalog.RESIST[element]


## Damage taken from standing in fire.
func fire_damage() -> float:
	return ElementCatalog.FIRE_DAMAGE[element]


## Its name without numbers, e.g. "Fast Frost Multipixel" or "Boss".
func display_name() -> String:
	var words: PackedStringArray = []
	for affix: int in AFFIX_NAMES:
		if has(affix):
			words.append(AFFIX_NAMES[affix])
	if element != ElementCatalog.NONE:
		words.append(ElementCatalog.NAMES[element])
	words.append(_name())
	return " ".join(words)


# "Den Boss", "Boss" or the kind's name.
func _name() -> String:
	if not has(BOSS):
		return EnemyCatalog.NAMES[kind]
	if from_den:
		return "Den Boss"
	return "Big Boss" if big else "Boss"


## The forecast line, e.g. "12 Multipixel · Lv 4 · Frost · Fast · 3 px".
func label() -> String:
	var parts: PackedStringArray = ["%d %s" % [count, _name()], "Lv %d" % level]
	if element != ElementCatalog.NONE:
		parts.append(ElementCatalog.NAMES[element])
	for affix: int in AFFIX_NAMES:
		if has(affix):
			parts.append(AFFIX_NAMES[affix])
	if size != EnemyCatalog.SIZES[kind]:
		parts.append("%d px" % size)
	return " · ".join(parts)


## Tooltip text: what its element and affixes mean.
func description() -> String:
	var lines: PackedStringArray = [EnemyCatalog.DESCRIPTIONS[kind]]
	if element != ElementCatalog.NONE:
		lines.append("%s: %s" % [ElementCatalog.NAMES[element], ElementCatalog.DESCRIPTIONS[element]])
	if has(FAST):
		lines.append("Fast: moves %d%% faster" % roundi((FAST_SPEED - 1.0) * 100.0))
	if has(TOUGH):
		lines.append("Tough: %d%% more HP" % roundi((TOUGH_HP - 1.0) * 100.0))
	if has(SAPPER):
		lines.append("Sapper: heads for your nearest building and blows up against it, badly hurting that building")
	if has(BOSS):
		lines.append("Boss: crushes walls and buildings in its way (not rock); a huge drop when it dies")
	if essence > 0:
		lines.append("Spills %d essence when it dies, for a transmitter or the core to pick up" % essence)
	if size != EnemyCatalog.SIZES[kind]:
		lines.append("Grown to %d px: more HP and rubble, slower" % size)
	return "\n".join(lines)
