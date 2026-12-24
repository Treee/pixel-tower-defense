class_name UpgradeCatalog
extends RefCounted
## Global upgrades for the current run: economy tracks are bought with rubble (Core repair with
## essence), combat tracks and unlocks with ore (see currency). Each track has levels; one purchase
## raises the level by one and applies to every building it concerns. Costs grow per level.
## Economy tracks come first (most add +15% per level), then
## three combat tracks per turret kind (damage, fire rate, range), then one-level unlocks
## for the turrets a run doesn't start with.

## The power grid's tracks (2026-12-23, DESIGN.md "Power grid"; these slots were the packet
## tracks): how fast transmitters build and repair in their reach,
const TRANSMITTER_BUILD_RATE: int = 0
## how fast each turret refills its magazine from the pool,
const REFILL_RATE: int = 1
## how much build power each generator makes,
const GENERATOR_OUTPUT: int = 2
const LINK_RANGE: int = 3
## and how fast the core builds and repairs in its reach (Core output raises its power).
const CORE_BUILD_RATE: int = 4
## How fast transmitters siphon the piles in their reach (was Grind speed, for extractors).
## Extractor reach and Ore yield went with the extractors (user, 2026-12-21): a transmitter's
## reach is its link range, and broken stone yields no ore.
const PICKUP_SPEED: int = 5
## How much a transmitter's store holds before it must ship.
const STORE_SIZE: int = 6
# (Collect radius was removed on 2026-12-15: the core picks up the whole hollow.)
const CORE_OUTPUT: int = 7
## The core slowly repairs itself: STEPS HP a minute per level, bought with essence (user,
## 2026-12-22: an upgrade of the rare resources, always slow).
const CORE_REPAIR: int = 8
## Share of a kill's rubble that drops: BASE_DEBRIS_EFFICIENCY plus its steps.
const DEBRIS_EFFICIENCY: int = 9
## Shots per build power of ammo, for every turret.
const AMMO_EFFICIENCY: int = 10
## Shots every turret's magazine holds (user, 2026-12-15: mortars ran dry after a shot or two).
const MAGAZINE_SIZE: int = 11
## Lowers how much each generator's price rises per generator owned (see generator_rise).
const GENERATOR_DESIGN: int = 12
## How far buildings and the core see (fog of war; turrets only shoot what is seen).
const SIGHT_RANGE: int = 13
## How high buildings and the core look out from, in levels (see over hills, not rock).
const MAST_HEIGHT: int = 14
## Storage tracks: STORAGE_START + ResourceCatalog id (the core's cap for that resource).
const STORAGE_START: int = 15
const RUBBLE_STORAGE: int = 15
const ORE_STORAGE: int = 16
const POWER_STORAGE: int = 17
## Combat tracks: COMBAT_START + turret kind * 3 + stat (see combat_track).
const COMBAT_START: int = 18
## Unlock tracks: UNLOCK_START + turret kind - 1 (railgun, mortar, pulse, flame; see unlock_track).
const UNLOCK_START: int = 33

## Debris efficiency before upgrades: half of a kill's rubble drops.
const BASE_DEBRIS_EFFICIENCY: float = 0.5
## Each generator costs this much more (as a share) per generator already owned, before upgrades.
const BASE_GENERATOR_RISE: float = 0.10

## Combat stats, in the order of each turret's three tracks.
enum Stat { DAMAGE, FIRE_RATE, RANGE }
const STAT_NAMES: Array[String] = ["Damage", "Fire rate", "Range"]

## The drawer's tabs (user, 2026-12-16): combat per turret, economy (income, power, storage),
## utility (the network and sight).
enum Tab { COMBAT, ECONOMY, UTILITY }
const TAB_NAMES: Array[String] = ["Combat", "Economy", "Utility"]
## Economy groups listed under Utility instead (the rest of the economy stays under Economy).
const UTILITY_GROUPS: Array[String] = ["Logistics", "Sight"]

const NAMES: Array[String] = [
	"Transmitter build rate", "Refill rate", "Generator output", "Link range", "Core build rate",
	"Pickup speed", "Store size",
	"Core output", "Core repair",
	"Debris efficiency", "Ammo efficiency", "Magazine size", "Generator design",
	"Sight range", "Mast height",
	"Rubble storage", "Ore storage", "Power storage",
	"Riveter damage", "Riveter fire rate", "Riveter range",
	"Drill damage", "Drill pulse rate", "Drill range",
	"Charge blast size", "Charge fire rate", "Charge range",
	"Emitter damage", "Emitter fire rate", "Emitter range",
	"Sprayer damage", "Sprayer spray rate", "Sprayer range",
	"Unlock drill", "Unlock charge", "Unlock emitter", "Unlock sprayer",
]
## Economy tracks: the heading they're listed under. Combat tracks: the turret's name.
const GROUPS: Array[String] = [
	"Logistics", "Logistics", "Power", "Logistics", "Logistics",
	"Pickup", "Pickup",
	"Core", "Core",
	"Drops", "Power", "Power", "Power",
	"Sight", "Sight",
	"Storage", "Storage", "Storage",
	"Riveter", "Riveter", "Riveter",
	"Drill", "Drill", "Drill",
	"Charge", "Charge", "Charge",
	"Emitter", "Emitter", "Emitter",
	"Sprayer", "Sprayer", "Sprayer",
	"Drill", "Charge", "Emitter", "Sprayer",
]
const DESCRIPTIONS: Array[String] = [
	"Transmitters build and repair faster in their reach",
	"Turrets refill their magazines faster from the build power pool",
	"Every generator makes more build power",
	"Transmitters and the core reach farther",
	"The core builds and repairs faster in its reach",
	"Transmitters pick up loose rubble and ore faster",
	"Transmitters hold more before they must ship",
	"The core makes more build power",
	"The core slowly repairs itself (never while destroyed)",
	"More of each kill's rubble drops (starts at half)",
	"Each build power of ammo gives turrets more shots",
	"Turrets hold more shots, so they fire longer when the pool runs dry or power is cut",
	"Each new generator's price rises less per generator you own",
	"Buildings and the core see farther (turrets only shoot what is seen)",
	"Buildings and the core look out from higher up and see over more hills (rock still blocks sight)",
	"The core holds more rubble",
	"The core holds more ore",
	"The core holds more build power",
	"Riveter shots hit harder",
	"Riveters fire more often (and use ammo faster)",
	"Riveters reach farther (sight stays the same)",
	"Drill beams hit harder",
	"Drills pulse more often: they ramp up faster (and use ammo faster)",
	"Drills reach farther (sight stays the same)",
	"Charge blasts cover a wider area",
	"Charges fire more often (and use ammo faster)",
	"Charges reach farther (they still need spotting)",
	"Emitter pulses hit harder",
	"Emitters pulse more often (and use ammo faster)",
	"Emitter pulses reach farther",
	"Sprayer water hits harder",
	"Sprayers spray more often (and use ammo faster)",
	"Sprayers reach farther",
	"Lets you build drills: a short beam held on one target that ramps up and pierces",
	"Lets you build charges: long-range lobbed blasts that also break terrain",
	"Lets you build emitters: pulse rings that damage everything close around them",
	"Lets you build sprayers: short cones of water that wet the ground",
]
## The first level's cost (in its currency); each further level costs COST_GROWTH times more.
const BASE_COSTS: Array[int] = [
	100, 120, 120, 150, 150, 120, 80, 150, 5,
	80, 120, 120, 200,
	120, 200,
	150, 100, 100,
	10, 10, 14,
	14, 14, 18,
	16, 16, 20,
	12, 12, 16,
	14, 14, 18,
	20, 30, 15, 25,
]
const COST_GROWTH: float = 1.6
## How much each storage level multiplies the core's cap for that resource.
const STORAGE_GROWTH: float = 2.0
## What one level adds: a share for most tracks, HP a minute for Core repair, nothing for unlocks.
## Storage tracks multiply instead: each level multiplies the cap by STORAGE_GROWTH, which
## outgrows COST_GROWTH, so saving up for any upgrade never hits a wall.
const STEPS: Array[float] = [
	0.15, 0.15, 0.15, 0.15, 0.15, 0.15, 0.15, 0.15, 2.0,
	0.10, 0.15, 0.25, 0.025,
	0.15, 1.0,
	0.0, 0.0, 0.0,
	0.15, 0.10, 0.10,
	0.15, 0.10, 0.10,
	0.15, 0.10, 0.10,
	0.15, 0.10, 0.10,
	0.15, 0.10, 0.10,
	0.0, 0.0, 0.0, 0.0,
]
## Range is capped lower: it widens every turret's search, the costliest part of the GPU pass.
const MAX_LEVELS: Array[int] = [
	10, 10, 10, 10, 10, 10, 10, 10, 5,
	5, 10, 10, 3,
	5, 3,
	10, 10, 10,
	10, 10, 5,
	10, 10, 5,
	10, 10, 5,
	10, 10, 5,
	10, 10, 5,
	1, 1, 1, 1,
]


static func count() -> int:
	return NAMES.size()


## The resource (a ResourceCatalog id) [param track] is bought with: rubble for the economy
## tracks (storage included), essence for Core repair, ore for combat tracks and unlocks.
static func currency(track: int) -> int:
	if track == CORE_REPAIR:
		return ResourceCatalog.ESSENCE
	return ResourceCatalog.RUBBLE if track < COMBAT_START else ResourceCatalog.ORE


## Share of a kill's rubble that drops at debris efficiency [param level].
static func debris_efficiency(level: int) -> float:
	return BASE_DEBRIS_EFFICIENCY + bonus(DEBRIS_EFFICIENCY, level)


## How much more each generator costs per generator owned at generator design [param level].
static func generator_rise(level: int) -> float:
	return maxf(BASE_GENERATOR_RISE - bonus(GENERATOR_DESIGN, level), 0.0)


## HP the core repairs a minute at Core repair [param level] (0 = none).
static func core_repair_per_minute(level: int) -> float:
	return bonus(CORE_REPAIR, level)


static func is_storage(track: int) -> bool:
	return track >= STORAGE_START and track < COMBAT_START


## The storage track that raises [param resource]'s cap (-1 if it has none).
static func storage_track(resource: int) -> int:
	return STORAGE_START + resource if STORAGE_START + resource < COMBAT_START else -1


## What the next level costs (in [method currency]) when the track is at [param level].
static func cost(track: int, level: int) -> int:
	return roundi(BASE_COSTS[track] * pow(COST_GROWTH, level))


static func is_maxed(track: int, level: int) -> bool:
	return level >= MAX_LEVELS[track]


## What [param level] levels add in total (0.45 = +45%).
static func bonus(track: int, level: int) -> float:
	if is_storage(track):
		return pow(STORAGE_GROWTH, level) - 1.0
	return STEPS[track] * level


## The multiplier a share track gives at [param level] (1.0 at level 0).
static func scale(track: int, level: int) -> float:
	return 1.0 + bonus(track, level)


## The drawer tab [param track] is listed on.
static func tab_of(track: int) -> Tab:
	if track >= COMBAT_START:
		return Tab.COMBAT
	return Tab.UTILITY if GROUPS[track] in UTILITY_GROUPS else Tab.ECONOMY


## The combat track for [param stat] of turret [param kind] (a BuildingCatalog turret kind).
static func combat_track(kind: int, stat: Stat) -> int:
	return COMBAT_START + kind * 3 + stat


static func is_unlock(track: int) -> bool:
	return track >= UNLOCK_START


## The track that unlocks turret [param kind], or -1 if it is available from the start.
static func unlock_track(kind: int) -> int:
	if kind <= BuildingCatalog.GUN or kind >= BuildingCatalog.TURRET_KINDS:
		return -1
	return UNLOCK_START + kind - 1


## The turret kind a combat or unlock track belongs to, or -1 for economy tracks.
static func kind_of(track: int) -> int:
	if is_unlock(track):
		return track - UNLOCK_START + 1
	if track >= COMBAT_START:
		return floori((track - COMBAT_START) / 3.0)
	return -1


## The unlock a track needs bought first (a locked turret's combat tracks), or -1.
static func required_unlock(track: int) -> int:
	if is_unlock(track) or track < COMBAT_START:
		return -1
	return unlock_track(kind_of(track))


## The total effect at [param level] as text, e.g. "+45%".
static func effect_text(track: int, level: int) -> String:
	if is_unlock(track):
		return "Unlocked" if level > 0 else "Locked"
	if is_storage(track):
		return "Cap ×%d" % roundi(scale(track, level))
	match track:
		DEBRIS_EFFICIENCY:
			return "%d%% of salvage drops" % roundi(debris_efficiency(level) * 100.0)
		MAST_HEIGHT:
			return "+%d levels" % roundi(bonus(track, level))
		CORE_REPAIR:
			return "%s HP a minute" % String.num(core_repair_per_minute(level), 1).trim_suffix(".0")
		GENERATOR_DESIGN:
			return "+%s%% per generator" % String.num(generator_rise(level) * 100.0, 1).trim_suffix(".0")
	return "+%d%%" % roundi(bonus(track, level) * 100.0)
