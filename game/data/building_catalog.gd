class_name BuildingCatalog
extends RefCounted
## Building kinds for the playable slice. Turrets are the combat buildings (kinds 0–4, ids
## match T_GUN.. in shaders/turret_common.glslinc, where their behavior and cooldowns live);
## utility buildings (transmitter, generator, extractor) come after them.
## Every building is placed as a blueprint and built by build-power packets from the network.

const GUN: int = 0
const RAIL: int = 1
const MORTAR: int = 2
const PULSE: int = 3
## Flame (user, 2026-12-15): a short cone that hurts every ground enemy in it and leaves fire
## under them; the answer to swarms.
const FLAME: int = 4
const TRANSMITTER: int = 5
const GENERATOR: int = 6
const EXTRACTOR: int = 7
## Kinds below this are turrets.
const TURRET_KINDS: int = 5

const NAMES: Array[String] = ["Gun", "Railgun", "Mortar", "Pulse", "Flame", "Transmitter", "Generator", "Extractor"]
## Build power needed to finish the building (one packet carries one).
const COSTS: Array[int] = [10, 25, 30, 15, 30, 6, 12, 15]
## Rubble paid when the blueprint is placed (a generator's price also rises with each
## generator owned: Buildings.placement_cost).
const RUBBLE_COSTS: Array[int] = [10, 25, 30, 15, 30, 6, 100, 15]
## Damage a building takes from enemy bites before it is wrecked and becomes a ruin (2026-12-14,
## first numbers): transmitters and generators are fragile.
const HP: Array[float] = [40.0, 50.0, 50.0, 60.0, 40.0, 25.0, 30.0, 40.0]
## Turret range in world pixels (sized for the 128 px slice world); for an extractor, half
## the side of the square it works; 0 for other utility buildings.
const RANGES: Array[float] = [20.0, 28.0, 34.0, 10.0, 12.0, 0.0, 0.0, 14.0]
## Sight radius in world pixels, for fog of war. The mortar sees less than it can reach,
## so it needs other buildings (or the core) to spot for it.
## Every sight +7 px (user, 2026-12-15): buildings see a bit past what they reach.
const SIGHTS: Array[float] = [29.0, 41.0, 21.0, 19.0, 21.0, 27.0, 15.0, 19.0]
## Shots a full magazine holds, and shots one build power of ammo brings (before the Ammo
## efficiency upgrade; 2026-12-13: 2x dearer than before the economy rework, after a first
## try at 2.5x starved the links). An extractor and a transmitter (2026-12-18: it picks up
## piles) use the same fields for their rubble store and the rubble one shipment carries.
## Rough damage per second of each turret kind at base (gun 1 every 0.25 s, railgun 3 every
## 1.5 s through several, mortar blasts, pulse 0.6 every 0.5 s to all near): only to size enemy
## buildings to the player's power (DenDirector), not used in combat. Flame: 0.75 every
## 0.25 s to every ground enemy in its cone, plus the fire it leaves.
const BASE_DPS: Array[float] = [4.0, 2.0, 4.0, 1.2, 3.0]
## The mortar held 4 until 2026-12-15 (user: it shot once or twice, then waited for ammo).
const MAGAZINES: Array[float] = [40.0, 8.0, 8.0, 12.0, 24.0, 40.0, 0.0, 40.0]
const AMMO_PER_PACKET: Array[float] = [5.0, 1.0, 0.5, 1.5, 2.5, 5.0, 0.0, 5.0]
## Bit per agent kind the turret may target (swarm, medium, digger, flyer). Flames can't
## reach flyers.
const WHITELISTS: Array[int] = [0xF, 0xE, 0xF, 0xF, 0x7, 0, 0, 0]
const COLORS: Array[Color] = [
	Color(0.95, 0.9, 0.3), Color(0.3, 0.9, 1.0), Color(1.0, 0.5, 0.2), Color(0.7, 0.45, 1.0),
	Color(1.0, 0.3, 0.15), Color(0.55, 1.0, 0.6), Color(1.0, 0.75, 0.35), Color(0.8, 0.6, 0.4),
]
## Each kind's 5x5 icon as a bitmask: bit y * 5 + x is lit. The GPU draws building bodies
## with it (mirrored in `turrets.glsl` GLYPHS: keep both in sync) and the UI makes its icons
## from it (UiIcons).
const GLYPHS: Array[int] = [4357252, 32537631, 15259182, 4543812, 15710404, 18157905, 6716620, 28869179]
const DESCRIPTIONS: Array[String] = [
	"Fast single shots (bludgeon)",
	"Pierces everything in a line; ignores swarm",
	"Slow area blast; also breaks terrain into rubble",
	"Damages everything close around it",
	"Sprays a short cone of flame: burns every ground enemy in it and sets the ground under them on fire; can't hit flyers",
	"Extends the network: links to the core or other transmitters in reach, and picks up rubble and ore lying within its link range",
	"Burns rubble into build power for blueprints",
	"Siphons loose rubble piles in its square; T cycles Gather, Cut marked (stone you marked with the Mark tool, 9) and Clear all (every stone and ore pixel in its square)",
]


static func is_turret(kind: int) -> bool:
	return kind >= 0 and kind < TURRET_KINDS


## Kinds that pick up piles into a store the network ships to the core: extractors and
## (2026-12-18) transmitters.
static func has_store(kind: int) -> bool:
	return kind == EXTRACTOR or kind == TRANSMITTER
