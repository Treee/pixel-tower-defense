# CaveLayout

`game/cave_layout.gd` · extends [StructureSites](StructureSites.md)

The underground world's plan (user, 2026-12-17; DESIGN.md "Stream, surges and noise"): the core's hollow with an ore deposit, closed by a shell of solid rock; beyond it caverns of different sizes (a few huge) joined by winding tunnels; sealed pockets (no tunnel reaches them) for nests and dens, the first one just past the shell. Everything else is rock out to the map's bedrock edge.

Built on the CPU from the seed, so the same map always gets the same plan, and the game knows where every pocket is. GpuWorld uploads `to_bytes()` to world_generate.glsl, which carves the shapes with noise-roughened edges.

## Properties

- `center: Vector2`
- `map_size: int`
- `hollow: float`: The hollow's radius (GpuWorld.clear_radius) and where the shell's rock ends.
- `shell_outer: float`
- `caverns: Array[Shape] = []`
- `tunnels: Array[Shape] = []`: Tunnel pieces, each tunnel a chain of them.
- `links: Array[Vector2i] = []`: Pairs of cavern indices joined by a tunnel.
- `pockets: Array[Shape] = []`
- `first_pocket: int = -1`: The pocket just past the shell (index in pockets, -1 if none fit).
- `ore_deposit: Shape = null`
- `pocket_deposits: Array[Shape] = []`: One deposit per pocket (same index), on its far wall from the core; empty with no pocket_ore_radius.

## Constants

- `OPEN: int = 0`: Shape kinds in the GPU record (CAVE_* in world_generate.glsl).
- `SHAPE_BYTES: int = 32`: Bytes per shape in the GPU buffer: a, b, radius, rough, kind, pad.
- `TUNNEL_PIECE: float = 18.0`: Tunnel pieces no longer than this (px) after winding.
- `CAVERN_TRIES: int = 80`: Tries per cavern and for all pockets together.
- `POCKET_SPACING: float = 3.0`: Least distance between pocket centers, in pocket radii.
- `CAVERN_ROUGH: float = 0.3`: How far noise moves a cavern's edge, as a share of its radius (most CAVERN_ROUGH_MAX px), and a tunnel's or pocket's edge (px).

Also: `ORE: int = 1`, `POCKET_TRIES: int = 1500`, `CAVERN_ROUGH_MAX: float = 14.0`, `TUNNEL_ROUGH: float = 2.0`, `POCKET_ROUGH: float = 3.0`

## Methods

- `static generate(settings: TerrainSettings, map_seed: int, size: int, hollow_radius: float) -> CaveLayout`: Lays out a map of *size* px for *settings* and *map_seed*, with the core's hollow *hollow_radius* px across from the center.
- `static segment_distance(q: Vector2, a: Vector2, b: Vector2) -> float`: Distance from *q* to the segment *a*-*b*.
- `shapes() -> Array[Shape]`: Every shape the GPU carves: caverns, tunnels, pockets, the ore deposits.
- `to_bytes(max_shapes: int) -> PackedByteArray`: The shapes as the GPU buffer (SHAPE_BYTES each), at most *max_shapes* of them.
- `open_distance(q: Vector2) -> float`: Least distance from *q* to any cavern or tunnel at its widest (its edge pushed out by its full roughness; negative inside one).
- `claim_pocket(slot: int, angle: float, first: bool) -> Vector2`: Takes a free pocket for structure *slot* near *angle* (a direction from the core) and returns its center (Vector2.INF when none is left). *first* asks for the pocket past the shell while nobody has had it; otherwise the free pocket nearest in direction, the nearer to the core of two alike. Pockets are used once, so a destroyed nest's replacement goes elsewhere.
- `claim(slot: int, angle: float, is_nest: bool) -> Vector2`: StructureSites: a nest gets the pocket past the shell while it is free.
- `free_pockets() -> int`: Pockets nobody has claimed yet (the first one included while free).

## Private methods

`_place_ore`, `_place_caverns`, `_try_cavern`, `_join_caverns`, `_clear_of_shell`, `_dig_tunnel`, `_keep_out`, `_place_first_pocket`, `_place_pockets`, `_add_pocket`, `_inside_map`

## class Shape

A piece of open ground: everything within `radius` of the segment a-b (a circle when a == b), its edge moved up to `rough` px by noise.

### Properties

- `a: Vector2`
- `b: Vector2`
- `radius: float`
- `rough: float`
- `kind: int`

### Methods

- `_init(from: Vector2, to: Vector2, size: float, roughness: float, shape_kind: int = OPEN) -> void`
- `distance_to(q: Vector2) -> float`: Distance from *q* to the shape's edge (negative inside), without the noise.

## Uses

[StructureSites](StructureSites.md), [TerrainSettings](TerrainSettings.md)

## Used by

[GpuWorld](GpuWorld.md)

## Tested by

[test_cave_layout](test_cave_layout.md), [test_cave_scenarios](test_cave_scenarios.md)
