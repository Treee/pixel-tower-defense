class_name BiomeCatalog
extends RefCounted
## Biomes of the surface world (user, 2026-12-21; DESIGN.md "Surface world and biomes"): each
## region of the map is one biome, picked by distance from the core (gentle near it, harsher
## farther out). A biome sets the land's shape (hills, cliffs, canyons, water, how much rock)
## and its colors. The whole table goes to the GPU as one buffer ([method to_bytes]), read by
## world_generate.glsl and world_render.glsl (struct Biome in biome.glslinc), so this file is
## the only place the numbers live.

const MEADOW: int = 0
const FOREST: int = 1
const BADLANDS: int = 2
const TUNDRA: int = 3
const VOLCANIC: int = 4
## Not a biome: maps without biome regions (the cave world, cocoon layouts, test arenas, old
## saved maps) keep the classic palette (BIOME_CLASSIC in biome.glslinc).
const CLASSIC: int = 255

const NAMES: Array[String] = ["Meadow", "Forest", "Badlands", "Tundra", "Volcanic"]

## Where a biome may appear: distance from the core as a share of half the map (1 = the middle
## of an edge, 1.41 = a corner), and how likely it is among the biomes allowed there.
const MIN_DISTANCE: Array[float] = [0.0, 0.15, 0.4, 0.5, 0.75]
const MAX_DISTANCE: Array[float] = [0.55, 1.05, 1.5, 1.5, 1.5]
const WEIGHT: Array[float] = [1.0, 1.3, 0.7, 0.8, 1.0]

## Land shape, multiplying TerrainSettings: hill height, cliff and canyon amounts. water is
## added to TerrainSettings.water_level (a share of the hill height).
const HILL: Array[float] = [0.7, 1.0, 1.25, 1.1, 1.3]
const CLIFF: Array[float] = [0.3, 0.7, 1.6, 0.9, 1.3]
const CANYON: Array[float] = [0.2, 0.6, 1.8, 0.7, 1.4]
const WATER: Array[float] = [0.0, 0.03, -0.1, 0.02, 0.0]
## How much rock (0 = bare land, 1 = rocky), ridges with gaps for chokepoints, grass, ore.
const ROCK: Array[float] = [0.2, 0.4, 0.75, 0.55, 0.85]
const RIDGE: Array[float] = [0.25, 0.4, 0.9, 0.6, 0.8]
const GRASS: Array[float] = [0.45, 1.2, 0.15, 0.25, 0.05]
const ORE: Array[float] = [0.8, 1.0, 1.2, 1.1, 1.4]
## Share of the rock that is soft dirt / hard rock (the rest stone; DESIGN.md "Hardness tiers").
const SOFT: Array[float] = [0.6, 0.5, 0.3, 0.3, 0.15]
const HARD: Array[float] = [0.15, 0.25, 0.45, 0.5, 0.65]

## Surface materials (phase 3, 2026-12-22). What fills a biome's basins: LIQUID_WATER, frozen
## LIQUID_ICE or LIQUID_LAVA.
const LIQUID_WATER: int = 0
const LIQUID_ICE: int = 1
const LIQUID_LAVA: int = 2
const LIQUID: Array[int] = [LIQUID_WATER, LIQUID_WATER, LIQUID_WATER, LIQUID_ICE, LIQUID_LAVA]
## How much of each (0 = none, 1 = a lot): tree trunks (in groves), dry brush, mud (wet lowlands),
## snow (covers the open floor).
const TREES: Array[float] = [0.15, 1.0, 0.0, 0.25, 0.0]
const BRUSH: Array[float] = [0.3, 0.1, 0.7, 0.0, 0.2]
const MUD: Array[float] = [0.3, 0.8, 0.0, 0.0, 0.0]
const SNOW: Array[float] = [0.0, 0.0, 0.0, 1.0, 0.0]
## Hazard pockets (phase 5, 2026-12-22; DESIGN.md "Phase 5 decisions"): the chance that a 56 px
## cell holds a sealed pocket of gas (in rock or under the floor), and the share of them that hold
## explosive gas (the rest poison gas).
const POCKETS: Array[float] = [0.08, 0.2, 0.3, 0.2, 0.35]
const EXPLOSIVE: Array[float] = [0.5, 0.25, 0.6, 0.5, 0.85]

## Colors. Kept dull (DESIGN.md palette rule): enemies and buildings keep the strong ones.
const GROUND: Array[Color] = [
	Color(0.30, 0.33, 0.17), Color(0.17, 0.14, 0.09), Color(0.40, 0.26, 0.16),
	Color(0.47, 0.51, 0.54), Color(0.14, 0.12, 0.12),
]
## Patches in the ground, mixed in by broad noise.
const GROUND_ALT: Array[Color] = [
	Color(0.35, 0.36, 0.19), Color(0.21, 0.17, 0.10), Color(0.48, 0.33, 0.19),
	Color(0.56, 0.60, 0.63), Color(0.20, 0.16, 0.15),
]
const ROCK_COLOR: Array[Color] = [
	Color(0.46, 0.44, 0.38), Color(0.35, 0.38, 0.31), Color(0.57, 0.39, 0.27),
	Color(0.37, 0.41, 0.47), Color(0.24, 0.21, 0.21),
]
const ROCK_ALT: Array[Color] = [
	Color(0.40, 0.40, 0.38), Color(0.30, 0.33, 0.30), Color(0.49, 0.32, 0.23),
	Color(0.31, 0.34, 0.39), Color(0.31, 0.20, 0.18),
]
const GRASS_COLOR: Array[Color] = [
	Color(0.40, 0.47, 0.21), Color(0.15, 0.27, 0.13), Color(0.46, 0.41, 0.22),
	Color(0.38, 0.44, 0.38), Color(0.30, 0.29, 0.18),
]
## Tree crowns (phase 4, canopy.glsl): Meadow's broadleaf, the Forest's deep green, Tundra's
## blue-green conifers (snow on top is added in the shader); the others have no trees, so theirs
## only show on painted trunks.
const CANOPY_COLOR: Array[Color] = [
	Color(0.27, 0.40, 0.15), Color(0.11, 0.25, 0.10), Color(0.33, 0.35, 0.16),
	Color(0.12, 0.24, 0.20), Color(0.22, 0.20, 0.12),
]

## Bytes per biome in the GPU buffer (struct Biome in biome.glslinc): six vec4 colors, then
## seventeen floats and three pads.
const BIOME_BYTES: int = 176
const COLORS_BYTES: int = 96


static func count() -> int:
	return NAMES.size()


## The name of biome [param id] ("" for CLASSIC or an unknown id).
static func name_of(id: int) -> String:
	return NAMES[id] if id >= 0 and id < count() else ""


## Whether biome [param id] may appear [param distance] (share of half the map) from the core.
static func allowed_at(id: int, distance: float) -> bool:
	return distance >= MIN_DISTANCE[id] and distance < MAX_DISTANCE[id]


## The whole table as the GPU buffer.
static func to_bytes() -> PackedByteArray:
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(count() * BIOME_BYTES)
	for id: int in count():
		var at: int = id * BIOME_BYTES
		var colors: Array[Color] = [GROUND[id], GROUND_ALT[id], ROCK_COLOR[id], ROCK_ALT[id], GRASS_COLOR[id],
			CANOPY_COLOR[id]]
		for i: int in colors.size():
			bytes.encode_float(at + i * 16, colors[i].r)
			bytes.encode_float(at + i * 16 + 4, colors[i].g)
			bytes.encode_float(at + i * 16 + 8, colors[i].b)
			bytes.encode_float(at + i * 16 + 12, 1.0)
		var values: Array[float] = [HILL[id], CLIFF[id], CANYON[id], WATER[id], ROCK[id], RIDGE[id],
			GRASS[id], ORE[id], SOFT[id], HARD[id], float(LIQUID[id]), TREES[id], BRUSH[id], MUD[id], SNOW[id],
			POCKETS[id], EXPLOSIVE[id]]
		for i: int in values.size():
			bytes.encode_float(at + COLORS_BYTES + i * 4, values[i])
	return bytes
