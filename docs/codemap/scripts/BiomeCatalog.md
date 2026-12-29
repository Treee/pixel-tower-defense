# BiomeCatalog

`game/data/biome_catalog.gd` · extends `RefCounted`

Biomes of the surface world (user, 2026-12-21; DESIGN.md "Surface world and biomes"): each region of the map is one biome, picked by distance from the core (gentle near it, harsher farther out). A biome sets the land's shape (hills, cliffs, canyons, water, how much rock) and its colors. The whole table goes to the GPU as one buffer (`to_bytes()`), read by world_generate.glsl and world_render.glsl (struct Biome in biome.glslinc), so this file is the only place the numbers live.

## Constants

- `CLASSIC: int = 255`: Not a biome: maps without biome regions (the cave world, cocoon layouts, test arenas, old saved maps) keep the classic palette (BIOME_CLASSIC in biome.glslinc).
- `MIN_DISTANCE: Array[float] = [0.0, 0.15, 0.4, 0.5, 0.75]`: Where a biome may appear: distance from the core as a share of half the map (1 = the middle of an edge, 1.41 = a corner), and how likely it is among the biomes allowed there.
- `HILL: Array[float] = [0.7, 1.0, 1.25, 1.1, 1.3]`: Land shape, multiplying TerrainSettings: hill height, cliff and canyon amounts. water is added to TerrainSettings.water_level (a share of the hill height).
- `ROCK: Array[float] = [0.2, 0.4, 0.75, 0.55, 0.85]`: How much rock (0 = bare land, 1 = rocky), ridges with gaps for chokepoints, grass, ore.
- `SOFT: Array[float] = [0.6, 0.5, 0.3, 0.3, 0.15]`: Share of the rock that is soft dirt / hard rock (the rest stone; DESIGN.md "Hardness tiers").
- `LIQUID_WATER: int = 0`: Surface materials (phase 3, 2026-12-22). What fills a biome's basins: LIQUID_WATER, frozen LIQUID_ICE or LIQUID_LAVA.
- `TREES: Array[float] = [0.15, 1.0, 0.0, 0.25, 0.0]`: How much of each (0 = none, 1 = a lot): tree trunks (in groves), dry brush, mud (wet lowlands), snow (covers the open floor).
- `POCKETS: Array[float] = [0.08, 0.2, 0.3, 0.2, 0.35]`: Hazard pockets (phase 5, 2026-12-22; DESIGN.md "Phase 5 decisions"): the chance that a 56 px cell holds a sealed pocket of gas (in rock or under the floor), and the share of them that hold explosive gas (the rest poison gas).
- `GROUND: Array[Color]`: Colors. Kept dull (DESIGN.md palette rule): enemies and buildings keep the strong ones.
- `GROUND_ALT: Array[Color]`: Patches in the ground, mixed in by broad noise.
- `CANOPY_COLOR: Array[Color]`: Tree crowns (phase 4, canopy.glsl): Meadow's broadleaf, the Forest's deep green, Tundra's blue-green conifers (snow on top is added in the shader); the others have no trees, so theirs only show on painted trunks.
- `BIOME_BYTES: int = 176`: Bytes per biome in the GPU buffer (struct Biome in biome.glslinc): six vec4 colors, then seventeen floats and three pads.

Also: `MEADOW: int = 0`, `FOREST: int = 1`, `BADLANDS: int = 2`, `TUNDRA: int = 3`, `VOLCANIC: int = 4`, `NAMES: Array[String]`, `MAX_DISTANCE: Array[float] = [0.55, 1.05, 1.5, 1.5, 1.5]`, `WEIGHT: Array[float] = [1.0, 1.3, 0.7, 0.8, 1.0]`, `CLIFF: Array[float] = [0.3, 0.7, 1.6, 0.9, 1.3]`, `CANYON: Array[float] = [0.2, 0.6, 1.8, 0.7, 1.4]`, `WATER: Array[float] = [0.0, 0.03, -0.1, 0.02, 0.0]`, `RIDGE: Array[float] = [0.25, 0.4, 0.9, 0.6, 0.8]`, `GRASS: Array[float] = [0.45, 1.2, 0.15, 0.25, 0.05]`, `ORE: Array[float] = [0.8, 1.0, 1.2, 1.1, 1.4]`, `HARD: Array[float] = [0.15, 0.25, 0.45, 0.5, 0.65]`, `LIQUID_ICE: int = 1`, `LIQUID_LAVA: int = 2`, `LIQUID: Array[int]`, `BRUSH: Array[float] = [0.3, 0.1, 0.7, 0.0, 0.2]`, `MUD: Array[float] = [0.3, 0.8, 0.0, 0.0, 0.0]`, `SNOW: Array[float] = [0.0, 0.0, 0.0, 1.0, 0.0]`, `EXPLOSIVE: Array[float] = [0.5, 0.25, 0.6, 0.5, 0.85]`, `ROCK_COLOR: Array[Color]`, `ROCK_ALT: Array[Color]`, `GRASS_COLOR: Array[Color]`, `COLORS_BYTES: int = 96`

## Methods

- `static count() -> int`
- `static name_of(id: int) -> String`: The name of biome *id* ("" for CLASSIC or an unknown id).
- `static allowed_at(id: int, distance: float) -> bool`: Whether biome *id* may appear *distance* (share of half the map) from the core.
- `static to_bytes() -> PackedByteArray`: The whole table as the GPU buffer.

## Used by

[GpuWorld](GpuWorld.md), [SurfaceLayout](SurfaceLayout.md)

## Tested by

[bench_surface_scenarios](bench_surface_scenarios.md), [test_pocket_scenarios](test_pocket_scenarios.md), [test_surface_layout](test_surface_layout.md), [test_surface_scenarios](test_surface_scenarios.md)
