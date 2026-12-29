class_name TerrainSettings
extends Resource
## Map generator settings: the shape of the land and how much water it holds. One Resource
## so a future generator screen can edit it and save presets as .tres files.
## Heights are in levels; every TIER_LEVELS levels is one tier (a contour band).

## Levels per tier (must match TIER in common.glslinc).
const TIER_LEVELS: float = 4.0

## World pixels across one rolling hill.
@export_range(8.0, 256.0) var hill_scale: float = 40.0
## Height of the highest hills, in levels.
@export_range(0.0, 32.0) var hill_height: float = 16.0
## How much of the map has terraced cliffs (0 = none, 1 = everywhere).
@export_range(0.0, 1.0) var cliff_amount: float = 0.35
## How many canyons cut through the land (0 = none).
@export_range(0.0, 1.0) var canyon_amount: float = 0.3
## Basins below this share of hill_height start filled with water.
@export_range(0.0, 1.0) var water_level: float = 0.22
## Height of the flat ground around the core, as a share of hill_height.
@export_range(0.0, 1.0) var plateau_height: float = 0.45
## How rich the ore veins in stone are (0 = no ore, 1 = wide, frequent veins).
@export_range(0.0, 1.0) var ore_richness: float = 0.4
## The cocoon: a solid stone disc around the core (its hollow is GpuWorld.clear_radius) that
## the player carves out; enemies come in through tunnels. Radius as a share of half the map
## (0 = no cocoon, 0.8 = most of the map).
@export_range(0.0, 1.0) var cocoon_size: float = 0.0
## Enemy tunnels from the cocoon's edge to the hollow, and how wide they are in pixels.
@export_range(0, 12) var tunnel_count: int = 4
@export_range(2.0, 64.0) var tunnel_width: float = 8.0
@export_group("Caves")
## The underground world (user, 2026-12-17; DESIGN.md "Stream, surges and noise"): solid rock
## to the map's edge with caverns, winding tunnels and sealed pockets for nests and dens (laid
## out by CaveLayout). The core's hollow is closed by a shell of rock. Replaces the cocoon.
@export var caves: bool = false
## Solid rock between the hollow's rim and the nearest cavern or tunnel, in pixels. The first
## nest's pocket sits just past it.
@export_range(8.0, 120.0) var shell_thickness: float = 32.0
## How many caverns, and their radius in pixels (small ones are commoner).
@export_range(0, 200) var cavern_count: int = 45
@export_range(4.0, 80.0) var cavern_min_radius: float = 12.0
@export_range(4.0, 120.0) var cavern_max_radius: float = 42.0
## Huge caverns on top, and their radius.
@export_range(0, 10) var huge_caverns: int = 3
@export_range(40.0, 200.0) var huge_radius: float = 90.0
## Least rock between two caverns, in pixels.
@export_range(2.0, 60.0) var cavern_gap: float = 14.0
## Tunnel width range in pixels; how much they wind (0 = straight); share of extra tunnels on
## top of the ones needed to join every cavern (loops).
@export_range(2.0, 40.0) var tunnel_min_width: float = 7.0
@export_range(2.0, 40.0) var tunnel_max_width: float = 16.0
@export_range(0.0, 1.0) var tunnel_wind: float = 0.45
@export_range(0.0, 1.0) var tunnel_loops: float = 0.3
## Sealed pockets for nests and dens, their radius, and the least rock round each one.
@export_range(0, 64) var pocket_count: int = 32
@export_range(8.0, 40.0) var pocket_radius: float = 17.0
@export_range(2.0, 40.0) var pocket_wall: float = 9.0
## An ore deposit on each pocket's far wall (from the core), radius in pixels (0 = none): what a
## player finds by digging out to a burrow or den (user, 2026-12-17; ore for now, a rarer
## material later).
@export_range(0.0, 12.0) var pocket_ore_radius: float = 5.0
## The ore deposit inside the hollow, radius in pixels (0 = none).
@export_range(0.0, 40.0) var hollow_ore_radius: float = 9.0
## Bedrock round the map's edge, in pixels.
@export_range(1, 32) var bedrock_border: int = 4
## Rock hardness (build order step 4, 2026-12-21; DESIGN.md "Hardness tiers"): how much of the
## stone is soft dirt (2 HP a pixel, quick to dig) and how much hard rock (12 HP, loud), the
## rest plain stone (4 HP). Hardness grows with distance from the core by hardness_depth (0 =
## the same everywhere): the shell round the hollow is mostly dirt, the far reaches hard rock.
@export_range(0.0, 1.0) var soft_dirt: float = 0.4
@export_range(0.0, 1.0) var hard_rock: float = 0.4
@export_range(0.0, 1.5) var hardness_depth: float = 0.6
@export_group("Surface")
## The surface world with biome regions (user, 2026-12-21; DESIGN.md "Surface world and
## biomes"): open land with height, split into regions whose biome (BiomeCatalog) depends on
## the distance from the core; nests and dens stand in clearings on open ground (SurfaceLayout).
## Ignored when caves is on.
@export var surface_biomes: bool = false
## World pixels per biome region (about how wide one is).
@export_range(48.0, 256.0) var region_size: float = 112.0
## How far noise bends the borders between regions, as a share of region_size.
@export_range(0.0, 0.6) var border_warp: float = 0.35
## Every region this close to the core (share of half the map) is Meadow.
@export_range(0.0, 1.0) var meadow_share: float = 0.3
## Clearings for nests and dens: how many of each, their radius and the least distance between
## two (px). The first nests sit in the nearest band, at least 50° apart.
@export_range(1, 24) var nest_sites: int = 10
@export_range(1, 3) var first_nests: int = 3
@export_range(0, 40) var den_sites: int = 18
@export_range(6.0, 32.0) var site_radius: float = 14.0
@export_range(20.0, 120.0) var site_spacing: float = 56.0
## Distance bands from the core, as shares of half the map: nests between nest_near and
## nest_far (the first ones near nest_near), dens from den_near out.
@export_range(0.1, 1.0) var nest_near: float = 0.32
@export_range(0.2, 1.4) var nest_far: float = 0.9
@export_range(0.1, 1.4) var den_near: float = 0.42
## Gas vents every map gets in its Meadow, so the player meets one near the core.
@export_range(0, 6) var meadow_vents: int = 2
@export_group("Vents")
## Vents at exact places, on top of the ones the surface generator makes: for handmade and test
## maps that need the same vent in the same spot whatever the seed.
@export var vents: Array[VentSpot] = []
@export_group("")

## How far explosions may dig below the original ground, in levels.
@export_range(0.0, 16.0) var dig_limit: float = 4.0
## Material sim passes run at generation so liquids and gases start at rest.
@export_range(0, 1024) var settle_passes: int = 256
