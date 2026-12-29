class_name BuildingCatalog
extends RefCounted
## Building kinds for the playable slice. Turrets are the combat buildings (kinds 0–4, ids
## match T_GUN.. in shaders/turret_common.glslinc, where their behavior and cooldowns live);
## utility buildings (transmitter, generator, refinery, extractor) come after them. (Not the
## first extractor, kind 7, which gathered piles and cut rock and went on 2026-12-21.)
## The five turret ids keep their stand-in names in code; players see the roster's working names
## (user, 2026-12-21; DESIGN.md "First set accepted"): GUN = Riveter, RAIL = Drill, MORTAR = Charge,
## PULSE = Emitter, FLAME = Sprayer.
## Every building is placed as a blueprint and built by build-power packets from the network.

const GUN: int = 0
const RAIL: int = 1
const MORTAR: int = 2
const PULSE: int = 3
## Sprayer (user, 2026-12-21; was the Flame): a short cone of water that hurts every ground
## enemy in it a little and wets the ground for a few seconds. Fire returns as its ammo (step 3).
const FLAME: int = 4
const TRANSMITTER: int = 5
const GENERATOR: int = 6
## Refinery (user, 2026-12-21; roster step 3): takes build power from the network as fuel
## and gives turrets within REFINERY_AURA charges of the element the player set on it
## (ElementCatalog.AMMO); a turret whose charges run out fires plain shots (DESIGN.md "Step 3").
## The base of all elemental ammo. Kind 7 was the extractor's until 2026-12-21.
const REFINERY: int = 7
## How far a refinery's aura reaches, in world pixels (from its center to a turret's).
const REFINERY_AURA: float = 12.0
## The element a new refinery's aura gives (ElementCatalog id) until the player picks another.
const REFINERY_ELEMENT: int = ElementCatalog.FIRE
## Extractor (user, 2026-12-28; #45, DESIGN.md "Extractor on gas vents"): stands on a gas vent and
## nowhere else, stops its leak and turns the gas into rubble straight for the core
## (Buildings.extract_rate_of).
const EXTRACTOR: int = 8
## Kinds below this are turrets.
const TURRET_KINDS: int = 5

const NAMES: Array[String] = ["Riveter", "Drill", "Charge", "Emitter", "Sprayer", "Transmitter", "Generator", "Refinery", "Extractor"]
## Build power needed to finish the building (one packet carries one).
const COSTS: Array[int] = [10, 25, 30, 15, 30, 6, 12, 20, 20]
## Rubble paid when the blueprint is placed (a generator's price also rises with each
## generator owned: Buildings.placement_cost).
const RUBBLE_COSTS: Array[int] = [10, 25, 30, 15, 30, 6, 100, 40, 60]
## Damage a building takes from enemy bites before it is wrecked and becomes a ruin (2026-12-14,
## first numbers): transmitters and generators are fragile.
const HP: Array[float] = [40.0, 50.0, 50.0, 60.0, 40.0, 25.0, 30.0, 30.0, 40.0]
## Turret range in world pixels (sized for the 128 px slice world); 0 for utility buildings.
## The Drill: 16 (user, 2026-12-21; the railgun reached 28). Every turret +2-4 px (user,
## 2026-12-23: "increase range a little bit"; were 20, 16, 34, 10, 12).
const RANGES: Array[float] = [23.0, 18.0, 38.0, 12.0, 14.0, 0.0, 0.0, 0.0, 0.0]
## Sight radius in world pixels, for fog of war. The mortar sees less than it can reach,
## so it needs other buildings (or the core) to spot for it.
## Every sight +7 px (user, 2026-12-15): buildings see a bit past what they reach. 2026-12-23:
## turret sights up with their ranges, the transmitter's with the link range (were 29, 25, 21,
## 19, 21, 27).
const SIGHTS: Array[float] = [32.0, 27.0, 25.0, 21.0, 23.0, 31.0, 15.0, 15.0, 15.0]
## Shots a full magazine holds, and shots one build power of ammo brings (before the Ammo
## efficiency upgrade; 2026-12-13: 2x dearer than before the economy rework, after a first
## try at 2.5x starved the links). A transmitter (2026-12-18: it picks up piles) uses the same
## fields for its rubble store and the rubble one shipment carries.
## Rough damage per second of each turret kind at base (gun 1 every 0.25 s, railgun 3 every
## 1.5 s through several, mortar blasts, pulse 0.6 every 0.5 s to all near): only to size enemy
## buildings to the player's power (DenDirector), not used in combat. Flame: 0.75 every
## 0.25 s to every ground enemy in its cone, plus the fire it leaves. 2026-12-21: the Drill
## 0.2 every 0.1 s ramping to 4x over 3 s (about 5 on average), the Sprayer 0.25 every 0.25 s.
const BASE_DPS: Array[float] = [4.0, 5.0, 4.0, 1.2, 1.0]
## The mortar held 4 until 2026-12-15 (user: it shot once or twice, then waited for ammo).
## The Drill (2026-12-21) fires 10 pulses a second: 60 held, 12 a packet (about the railgun's
## packets per second of firing). A refinery's are its fuel tank, in build power (one packet
## brings one).
const MAGAZINES: Array[float] = [40.0, 60.0, 8.0, 12.0, 24.0, 40.0, 0.0, 20.0, 0.0]
const AMMO_PER_PACKET: Array[float] = [5.0, 12.0, 0.5, 1.5, 2.5, 5.0, 0.0, 1.0, 0.0]
## Bit per agent kind the turret may target (swarm, multipixel, digger, flyer). The Drill holds
## its beam for bigger prey (swarm pixels on the line are still hit); the Sprayer can't reach
## flyers.
const WHITELISTS: Array[int] = [0xF, 0xE, 0xF, 0xF, 0x7, 0, 0, 0, 0]
const COLORS: Array[Color] = [
	Color(0.95, 0.9, 0.3), Color(0.3, 0.9, 1.0), Color(1.0, 0.5, 0.2), Color(0.7, 0.45, 1.0),
	Color(0.35, 0.65, 1.0), Color(0.55, 1.0, 0.6), Color(1.0, 0.75, 0.35), Color(1.0, 0.35, 0.15),
	Color(0.95, 0.5, 0.8),
]
## Each kind's 5x5 icon as a bitmask: bit y * 5 + x is lit. The GPU draws building bodies
## with it (mirrored in `turrets.glsl` GLYPHS: keep both in sync) and the UI makes its icons
## from it (UiIcons).
const GLYPHS: Array[int] = [4357252, 32537631, 15259182, 4543812, 15710404, 18157905, 6716620, 33226062, 22506965]
const DESCRIPTIONS: Array[String] = [
	"Fast single shots; the cheap starter (bludgeon)",
	"Holds a short beam on one target, ramping up to 4x over 3 s; pierces everything on the line and bores rock behind it; ignores swarm",
	"Lobbed blast that needs no sight; craters terrain into rubble",
	"Pulse ring: damages everything close around it and cracks marked rock in reach",
	"Sprays a short cone of water: a little damage to every ground enemy in it, wets the ground for a few seconds and puts out fire; can't hit flyers",
	"Remote build power: speeds up building and repair of everything in its reach (several add up), and picks up rubble and ore lying within its reach",
	"Burns rubble into build power for blueprints",
	"Turns build power from the network into element charges for turrets close by; pick its element (Fire, Frost, Lightning, Acid, Poison) in the inspector. Fire: the Sprayer becomes a flamethrower, the Charge leaves burning ground. Out of charges, turrets fire plain shots",
	"Stands on a gas vent, and only there: stops the leak and turns the gas into rubble, straight to the core. Explosive gas pays more than poison. Wrecked, it lets out a burst of gas",
]


static func is_turret(kind: int) -> bool:
	return kind >= 0 and kind < TURRET_KINDS


## Kinds the network sends ammo packets to: turrets (shots) and refineries (fuel).
static func uses_ammo(kind: int) -> bool:
	return is_turret(kind) or kind == REFINERY


## Kinds that pick up piles into a store the network ships to the core: transmitters
## (2026-12-18).
static func has_store(kind: int) -> bool:
	return kind == TRANSMITTER
