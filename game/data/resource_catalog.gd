class_name ResourceCatalog
extends RefCounted
## The materials the player collects and spends, in display order. Tiers from DESIGN.md:
## rubble (common debris) → ore (dug from veins by turrets) → crystal → essence (later). Build power
## is made from rubble at the core and by generators, stored in the core and sent out as packets
## (construction and ammo). Essence comes from den bosses' shards (and destroyed nests); it buys
## Core repair (user, 2026-12-22), its only use so far.

const RUBBLE: int = 0
const ORE: int = 1
const POWER: int = 2
const ESSENCE: int = 3

const NAMES: Array[String] = ["Rubble", "Ore", "Power", "Essence"]
const COLORS: Array[Color] = [Color(0.85, 0.75, 0.6), Color(0.95, 0.55, 0.3), Color(1.0, 0.85, 0.4),
	Color(0.85, 0.5, 1.0)]
## Most the core holds of each before storage upgrades; income past it is lost. Essence has
## no storage upgrade.
const BASE_CAPACITY: Array[int] = [1500, 200, 100, 99999]


static func count() -> int:
	return NAMES.size()
