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

## A stone cell's hardness in bits 25-26 (HARDNESS_SHIFT and HARD_* in common.glslinc): 0 is
## plain stone, so painting STONE alone gives stone. Paint dirt with
## STONE | (HARD_DIRT << HARDNESS_SHIFT).
const HARDNESS_SHIFT: int = 25
const HARD_STONE: int = 0
const HARD_DIRT: int = 1
const HARD_ROCK: int = 2
## Rock hit points (ROCK_HP_* in common.glslinc) by hardness, and ore's.
const ROCK_HP: Dictionary[int, float] = {HARD_STONE: 4.0, HARD_DIRT: 2.0, HARD_ROCK: 12.0}
const ROCK_HP_ORE: float = 8.0
## Life-byte wear that means worn through (ROCK_WEAR_UNITS).
const ROCK_WEAR_UNITS: float = 240.0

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


## What the player calls stone of [param hardness] (HARD_*).
static func stone_name(hardness: int) -> String:
	match hardness:
		HARD_DIRT:
			return "Soft dirt"
		HARD_ROCK:
			return "Hard rock"
	return "Stone"


## Hardness (HARD_*) of a world [param cell] value; HARD_STONE for anything but stone.
static func hardness_of(cell: int) -> int:
	return (cell >> HARDNESS_SHIFT) & 3 if cell & 0xFF == STONE else HARD_STONE


## Hit points a stone or ore [param cell] has when whole (0 for other materials).
static func rock_hp(cell: int) -> float:
	match cell & 0xFF:
		ORE:
			return ROCK_HP_ORE
		STONE:
			return ROCK_HP[hardness_of(cell)]
	return 0.0
