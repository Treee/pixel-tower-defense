class_name TechCatalog
extends RefCounted
## The tech tree's first slice (user, 2026-12-29; DESIGN.md "Progression: the first slice"): four
## simple tracks bought with tech points, whose levels stay for every later run. Prices and effects
## come from ProgressionSettings (SETTINGS), the same numbers and formulas ProgressionSim uses, so
## the real pace can be compared with the model's. LifetimeProgress holds the levels.

## Damage: all turrets hit harder. Economy: more income. Worth: kills are worth more (milestones
## and tech points). Start: runs begin some waves later, with the resources those would have given.
enum Track { DAMAGE, ECONOMY, WORTH, START }
const NAMES: PackedStringArray = ["Damage", "Economy", "Worth", "Head start"]
## The names levels are saved under: never change one.
const KEYS: PackedStringArray = ["damage", "economy", "worth", "start"]
const DESCRIPTIONS: PackedStringArray = [
	"All turrets do more damage",
	"More rubble and ore from what is picked up, faster extractors, and more build power",
	"Every kill is worth more, for milestones and tech points",
	"Runs begin at a later wave, with the resources the skipped waves would have given",
]
const SETTINGS: ProgressionSettings = preload("res://game/data/progression_default.tres")


static func count() -> int:
	return NAMES.size()


## Levels each track has for now: the first ring's, until ascensions open more.
static func max_level() -> int:
	return SETTINGS.levels_per_ring


static func is_maxed(level: int) -> bool:
	return level >= max_level()


## Tech points the next level of [param track] costs at [param level].
static func cost(track: Track, level: int) -> int:
	return roundi(cost_in(SETTINGS, track, level))


## Tech points all levels of [param track] up to [param level] cost together.
static func total_cost(track: Track, level: int) -> int:
	var total: int = 0
	for step: int in level:
		total += cost(track, step)
	return total


## What [param level] of [param track] multiplies its damage, income or kill worth by (1 for Start).
static func scale(track: Track, level: int) -> float:
	return scale_in(SETTINGS, track, level)


## What Damage [param level] multiplies turret [param kind]'s damage scale by. A Charge's scale is
## its blast's radius, so it grows by the root: the area it hits grows as much as the others' damage.
static func turret_damage(kind: int, level: int) -> float:
	var value: float = scale(Track.DAMAGE, level)
	return sqrt(value) if kind == BuildingCatalog.MORTAR else value


## Waves a run skips at Start [param level].
static func waves_skipped(level: int) -> int:
	return SETTINGS.start_waves_per_level * level


## The whole effect at [param level] as text, e.g. "+25%".
static func effect_text(track: Track, level: int) -> String:
	if track == Track.START:
		return "Wave %d" % (waves_skipped(level) + 1)
	return "+%d%%" % roundi((scale(track, level) - 1.0) * 100.0)


## [method cost] with other knobs (the simulator's), not rounded.
static func cost_in(knobs: ProgressionSettings, track: Track, level: int) -> float:
	match track:
		Track.DAMAGE:
			return knobs.damage_cost * pow(knobs.damage_cost_growth, level)
		Track.ECONOMY:
			return knobs.economy_cost * pow(knobs.economy_cost_growth, level)
		Track.WORTH:
			return knobs.worth_cost * pow(knobs.worth_cost_growth, level)
	return knobs.start_cost * pow(knobs.start_cost_growth, level)


## [method scale] with other knobs (the simulator's).
static func scale_in(knobs: ProgressionSettings, track: Track, level: int) -> float:
	match track:
		Track.DAMAGE:
			return pow(knobs.damage_per_level, level)
		Track.ECONOMY:
			return pow(knobs.economy_per_level, level)
		Track.WORTH:
			return pow(knobs.worth_per_level, level)
	return 1.0
