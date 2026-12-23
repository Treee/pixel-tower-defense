# SurfaceLayout

`game/surface_layout.gd` · extends [StructureSites](StructureSites.md)

The surface world's plan (user, 2026-12-21; DESIGN.md "Surface world and biomes"): the map split into biome regions, and the clearings where nests and dens stand.

Regions: one seed point per cell of a grid (region_size px), jittered inside its cell; each pixel belongs to the nearest seed (the GPU bends the borders with noise). A region's biome is picked by its distance from the core (BiomeCatalog's bands), Meadow all round the core, then smoothed so neighbors tend to share a biome and regions merge into bigger areas.

Sites: clearings on open ground, flattened and emptied by the generator. Nests sit in a band at middle distance (the first few in its near edge, spread round the core), dens farther out.

Built on the CPU from the seed, so the same map always gets the same plan. GpuWorld uploads `regions_to_bytes()` and `sites_to_bytes()` to world_generate.glsl.

## Properties

- `center: Vector2`
- `map_size: int`
- `region_size: float`
- `side: int`: Regions per side of the grid.
- `seeds: PackedVector2Array = PackedVector2Array()`: Each region's seed point and biome (row-major, side × side).
- `biomes: PackedInt32Array = PackedInt32Array()`
- `sites: Array[Site] = []`

## Constants

- `REGION_BYTES: int = 16`: Bytes per region (seed x, y, biome, pad) and per site (x, y, radius, kind) in the GPU buffers.
- `NEST: int = 0`: Site kinds in the GPU record.
- `JITTER: float = 0.4`: How far a seed may sit from its cell's middle, as a share of the cell.
- `SMOOTH_ROUNDS: int = 2`: Smoothing: rounds, and the chance a region takes its neighbors' commonest biome in a round.
- `FIRST_NEST_ANGLE: float = deg_to_rad(50.0)`: Least angle between the first nests (radians).
- `FIRST_BAND: float = 0.1`: How wide the band of the first nests is (share of half the map past nest_near).
- `PX_PER_RADIAN: float = 120.0`: Claiming: a radian off in direction weighs like this many px farther out.

Also: `SITE_BYTES: int = 16`, `DEN: int = 1`, `SMOOTH_CHANCE: float = 0.6`, `SITE_TRIES: int = 2000`

## Methods

- `static generate(settings: TerrainSettings, map_seed: int, size: int, hollow_radius: float) -> SurfaceLayout`: Lays out a map of *size* px for *settings* and *map_seed*, with the core's plateau *hollow_radius* px across from the center.
- `distance_share(q: Vector2) -> float`: Distance of *q* from the core as a share of half the map (1 = the middle of an edge).
- `region_count() -> int`
- `biome_at(q: Vector2) -> int`: The biome of the region whose seed is nearest *q* (without the GPU's bent borders).
- `regions_to_bytes() -> PackedByteArray`: The regions as the GPU buffer (REGION_BYTES each, row-major).
- `sites_to_bytes(max_sites: int) -> PackedByteArray`: The sites as the GPU buffer (SITE_BYTES each), at most *max_sites* of them.
- `claim(slot: int, angle: float, is_nest: bool) -> Vector2`: StructureSites: the free site of the right kind that is nearest in direction and distance (a radian off weighs like PX_PER_RADIAN px farther), so nests fill the near band first.
- `free_sites() -> int`: Sites nobody has claimed yet.

## Private methods

`_place_regions`, `_pick_biome`, `_smooth`, `_place_sites`, `_scatter`, `_fits`

## class Site

A clearing for a nest or den.

### Properties

- `position: Vector2`
- `radius: float`
- `is_nest: bool`

### Methods

- `_init(at: Vector2, size: float, nest: bool) -> void`

## Uses

[BiomeCatalog](BiomeCatalog.md), [StructureSites](StructureSites.md), [TerrainSettings](TerrainSettings.md)

## Used by

[GpuWorld](GpuWorld.md)

## Tested by

[test_surface_layout](test_surface_layout.md), [test_surface_scenarios](test_surface_scenarios.md)
