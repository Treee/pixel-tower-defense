class_name ElementCatalog
extends RefCounted
## Elemental affinities an enemy variant can roll (shown by its color). Each element resists one
## damage type, is weak to another and has one effect. Damage types are what the turrets
## deal: the gun hits (bludgeon), the railgun pierces, the mortar blasts (and sets fires),
## the pulse damages everything in an area.

const NONE: int = 0
const FIRE: int = 1
const FROST: int = 2
const ELECTRIC: int = 3
const ACID: int = 4
## Turret ammo only (EL_POISON in common.glslinc): enemies don't roll it, so it has no NAMES entry.
const POISON: int = 5

## Elements a refinery can make into ammo (user, 2026-12-21: the player picks one per refinery).
const AMMO: Array[int] = [FIRE, FROST, ELECTRIC, ACID, POISON]
## Ammo names and colors by element id (Electric is "Lightning" as ammo; Poison is ammo only).
const AMMO_NAMES: Array[String] = ["Plain", "Fire", "Frost", "Lightning", "Acid", "Poison"]
const AMMO_COLORS: Array[Color] = [
	Color(1, 1, 1), Color(1.0, 0.35, 0.1), Color(0.6, 0.85, 1.0), Color(1.0, 1.0, 0.6), Color(0.4, 1.0, 0.3),
	Color(0.7, 0.35, 0.9),
]
## What each ammo does to an enemy it hits, by element id.
const AMMO_EFFECTS: Array[String] = [
	"", "burns (not wet enemies)", "chills; freezes wet enemies", "more damage to wet enemies", "corrodes",
	"damage over time",
]

## Damage types, in the order of RESIST's columns (and the GPU variant's resist vec4).
const BLUDGEON: int = 0
const PIERCE: int = 1
const BLAST: int = 2
const AREA: int = 3

## Damage taken by a resisted type, and by the type an element is weak to.
const RESISTED: float = 0.5
const WEAK: float = 1.5

const NAMES: Array[String] = ["", "Fire", "Frost", "Electric", "Acid"]
const COLORS: Array[Color] = [
	Color(1, 1, 1), Color(1.0, 0.35, 0.1), Color(0.6, 0.85, 1.0), Color(1.0, 1.0, 0.6), Color(0.4, 1.0, 0.3),
]
## Damage taken per damage type (bludgeon, pierce, blast, area).
const RESIST: Array[Vector4] = [
	Vector4(1.0, 1.0, 1.0, 1.0),
	Vector4(1.0, WEAK, RESISTED, 1.0), # Fire: resists blast, weak to pierce.
	Vector4(RESISTED, 1.0, WEAK, 1.0), # Frost: resists hits, weak to blast and fire.
	Vector4(WEAK, 1.0, 1.0, RESISTED), # Electric: resists area, weak to hits.
	Vector4(1.0, RESISTED, 1.0, WEAK), # Acid: resists pierce, weak to area.
]
## Damage taken from standing in fire (fire mobs are immune; frost burns like blast).
const FIRE_DAMAGE: Array[float] = [1.0, 0.0, WEAK, 1.0, 1.0]
const DESCRIPTIONS: Array[String] = [
	"",
	"Resists mortar blasts, immune to fire; weak to railguns. Bursts into burning ground when it dies, which burns buildings",
	"Resists gun hits; weak to mortar blasts and fire. Chills buildings it comes close to: their turrets fire at half rate",
	"Resists pulses; weak to gun hits. Sets off an EMP when it dies: buildings near it go dark for 1.5 s (no firing, gathering or powering: what only a dark transmitter reaches loses power), then shrug off EMPs for 5 s",
	"Resists railguns; weak to pulses. Digs through rock; leaves acid when it dies, which eats stone and walls and corrodes buildings",
]


static func count() -> int:
	return NAMES.size()
