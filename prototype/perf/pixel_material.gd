class_name PixelMaterial
extends RefCounted
## Material ids of world cells. Must match the defines in shaders/common.glslinc.

const EMPTY: int = 0
const STONE: int = 1
const RUBBLE: int = 2
const GRASS: int = 3
const WATER: int = 4
const OIL: int = 5
const FIRE: int = 6
const POISON: int = 7
const EXPLOSIVE: int = 8
const BLAST: int = 9
const WALL: int = 10
const CORE: int = 11
const SMOKE: int = 12
const ORE: int = 13
const ORE_BITS: int = 14
const ACID: int = 15
const BEDROCK: int = 16
## Essence shards, spilled by a den boss's death (user, 2026-12-17).
const ESSENCE: int = 17

const NAMES: Dictionary[int, String] = {
	EMPTY: "Dig (empty)", STONE: "Stone", RUBBLE: "Rubble", GRASS: "Grass", WATER: "Water",
	OIL: "Oil", FIRE: "Fire", POISON: "Poison gas", EXPLOSIVE: "Explosive gas", BLAST: "Blast",
	WALL: "Wall", CORE: "Core", SMOKE: "Smoke", ORE: "Ore", ORE_BITS: "Ore bits", ACID: "Acid", BEDROCK: "Bedrock",
	ESSENCE: "Essence shards",
}


## A loose pile that extractors and the core pick up; its life byte holds its units.
static func is_debris(material: int) -> bool:
	return material == RUBBLE or material == ORE_BITS or material == ESSENCE


## The name the player sees for [param material] (NAMES is the paint brush's list).
static func display_name(material: int) -> String:
	if material == EMPTY:
		return "Ground"
	return NAMES.get(material, "Unknown")


## Solid ground (mirrors is_solid in common.glslinc): no building stands on it.
static func is_solid(material: int) -> bool:
	return material in [STONE, WALL, CORE, ORE, BEDROCK]
