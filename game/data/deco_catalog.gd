class_name DecoCatalog
extends RefCounted
## Floor decoration of the surface world (phase 2; DESIGN.md "Surface world, phase 2 as built"):
## looks only. Each pixel holds one byte in GpuWorld's deco image: the kind in bits 0-4, a
## variant in bits 5-7. The ids mirror DECO_* in deco.glslinc; the generator picks them by biome
## and world_render.glsl colors them.

const NONE: int = 0
const FLOWER: int = 1
const TUFT: int = 2
const PEBBLE: int = 3
const CLOVER: int = 4
const LEAF: int = 5
const ROOT: int = 6
const MUSHROOM: int = 7
const FERN: int = 8
const CRACK: int = 9
const RIPPLE: int = 10
const BONE: int = 11
const FROST: int = 12
const DRIFT: int = 13
const ASH: int = 14
const CINDER: int = 15
const EMBER: int = 16
const SCORCH: int = 17
## Hidden things (phase 5): sealed gas pockets (variant = hint strength), their stains, den cracks
## (variant 4-7 glowing while the den sleeps).
const POCKET_GAS: int = 18
const POCKET_POISON: int = 19
const STAIN_GAS: int = 20
const STAIN_POISON: int = 21
const DEN_CRACK: int = 22
## Vents: fixed openings that leak their gas for good (variant 0 = throat, 1 = rim).
const VENT_GAS: int = 23
const VENT_POISON: int = 24
## Hints at hidden things: placed by what they hint at, not by biome.
const HINTS: Array[int] = [POCKET_GAS, POCKET_POISON, STAIN_GAS, STAIN_POISON, DEN_CRACK, VENT_GAS, VENT_POISON]

const NAMES: Array[String] = [
	"", "Flowers", "Grass tuft", "Pebbles", "Clover", "Leaf litter", "Roots", "Mushrooms", "Fern",
	"Cracked earth", "Sand ripples", "Bones", "Frost", "Snow drift", "Ash", "Cinders",
	"Glowing cracks", "Scorch marks", "Gas pocket", "Poison pocket", "Yellowed ground", "Sickly stain",
	"Den cracks", "Gas vent", "Poison vent",
]

## The kinds each biome's generator may stamp (BiomeCatalog ids; scorch comes from fire anywhere).
const BY_BIOME: Array[Array] = [
	[FLOWER, TUFT, PEBBLE, CLOVER],
	[FERN, MUSHROOM, PEBBLE, LEAF, ROOT],
	[PEBBLE, BONE, TUFT, CRACK, RIPPLE],
	[PEBBLE, TUFT, FROST, DRIFT],
	[CINDER, PEBBLE, ASH, EMBER],
]


## The kind of a deco byte [param value] (bits 0-4).
static func kind_of(value: int) -> int:
	return value & 31


## The variant of a deco byte [param value] (bits 5-7): a color, or a strength (scorch, heat).
static func variant_of(value: int) -> int:
	return (value >> 5) & 7


## The name of kind [param kind] ("" for NONE or an unknown id).
static func name_of(kind: int) -> String:
	return NAMES[kind] if kind > 0 and kind < NAMES.size() else ""
