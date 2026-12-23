# HordeLayer

`prototype/perf/horde_layer.gd` · extends `RefCounted`

The pixel horde inside GpuWorld (docs/pixel_horde_plan.md): every world pixel holds a stack of enemies of one kind, which flows toward the core down the game's flow field. GpuWorld owns one when `GpuWorld.pixel_horde` is on and calls it from the render thread: it holds the horde's buffers and pipeline and records its passes into GpuWorld's compute list. Phase A: moving, blocking, biting buildings, hitting the core, drawing. Phase B: a damage buffer the turrets and bullets hit (horde_hit.glslinc), turned into kills at the start of each tick with the top enemy's wound carrying over; a kind table (HP, resist, worth); targeting bins turrets aim with. Phase C: ground statuses and pushes, `STATUS_WORDS` per pixel (horde_common.glslinc), raised by hitters and ticked down by the damage pass. Phase E: element kinds (kind = element id) with their own caps and colors; their kills set off the element's death effect by chance, frost stacks chill buildings (element_effects.glslinc). Diggers (kind 5) follow their own field, where rock and buildings cost little more than open ground, and dig through what is in their way, faster the more of them are in the stack. Flyers (kind 6) fly: their own field (only rock blocks it), over walls and buildings, buzzing and clumping into flocks. Layers (user, 2026-12-21): the cells, damage and statuses hold one map-sized slice per layer (`LAYERS`: ground, air, underground), so flyers pass over walkers. Diggers spawn underground, tunnel hidden and out of reach, and surface near the player's buildings.

## Constants

- `LAYERS: int = 3`: Layers (HL_* in horde_common.glslinc): each holds a map-sized slice of cells, damage, statuses.
- `STATS_WORDS: int = 4`: Counters per tick: alive, reached the core, spawned, killed.
- `MAX_SPAWN_RINGS: int = 32`: Spawn rings one tick takes at most (each has an open pixel counter after the counters); more wait for the next tick.
- `SPAWN_GRACE_TICKS: int = 10`: Ticks the passes keep running after the last spawn before a zero "alive" count may stop them (the readback runs a frame or two behind).
- `KINDS: int = 16`: Horde kinds in the table (HORDE_KINDS in horde_common.glslinc), and one record's size.
- `BIN_PX: int = 16`: Targeting bin side in pixels (HORDE_BIN).
- `WOUND_STEPS: int = 65536`: Wound steps per HP share (the cell's top 16 bits).
- `KIND_PLAIN: int = 0`: Plain enemies (HK_PLAIN). The element walkers' kinds are their ElementCatalog ids (FIRE 1 .. ACID 4): `kind_for()`.
- `KIND_DIGGER: int = 5`: Diggers (HK_DIGGER): plain 1 px diggers.
- `KIND_FLYER: int = 6`: Flyers (HK_FLYER): plain 2 px flyers, one pixel in the horde.
- `KINDS_USED: int = 7`: Horde kinds in use: plain, the four element walkers, diggers, flyers.
- `PLAIN_CAP: int = 255`: The most enemies of a kind one pixel holds (user, 2026-12-21): plain 255, element kinds 32, diggers 16, flyers 64.
- `DIGGER_COLOR: Color = Color(0.72, 0.42, 1.0)`: Diggers' color: violet, apart from the brown rock they dig in and the element colors.
- `FLYER_COLOR: Color = Color(1.0, 0.45, 0.68)`: Flyers' color: rose pink (user, 2026-12-21: the old pale teal sat too close to the core and the walkers).
- `STATUS_WORDS: int = 2`: Ground status words per pixel (HORDE_STATUS_WORDS): status k is byte k % 4 of word k / 4, in ticks; word 1 bytes 2-3 hold a push.
- `PUSH_SHIFT: int = 16`: A push in word 1 (HPUSH_SHIFT, HPUSH_STRONG): ticks in bits 16-23, direction 24-26, strong 27.

Also: `SHADER: RDShaderFile = preload("res://prototype/perf/shaders/horde.glsl")`, `MODE_SPAWN: int = 0`, `MODE_PROPOSE: int = 1`, `MODE_ACCEPT: int = 2`, `MODE_APPLY: int = 3`, `MODE_RENDER: int = 4`, `MODE_DAMAGE: int = 5`, `MODE_SPAWN_AREA: int = 6`, `MODE_SURFACE: int = 7`, `LAYER_GROUND: int = 0`, `LAYER_AIR: int = 1`, `LAYER_UNDER: int = 2`, `KIND_BYTES: int = 48`, `ELEMENT_CAP: int = 32`, `DIGGER_CAP: int = 16`, `FLYER_CAP: int = 64`, `PUSH_STRONG: int = 8`

## Enums

- `Look { SMOOTH, TEXTURED }`: Looks of the dense part (user, 2026-12-21: wants to see both before deciding).

## Methods

- `init(world: RID, dist: RID, color: RID, height: RID, vis: RID, occupancy: RID, turrets: RID, building_damage: RID, world_stats: RID, blasts: RID, xp_gain: RID, building_status: RID, dig_dist: RID, fly_dist: RID) -> void`: Render thread: makes the buffers and the uniform set over GpuWorld's textures and buffers. Call `make_buffers()` first: GpuWorld binds the cells, damage, kinds and bins into the turrets and bullets passes too.
- `make_buffers(rd: RenderingDevice, size: int) -> void`: Render thread: the buffers other passes share (cells, damage, kinds, bins, ground statuses) and the counters. With *size* 0 they are tiny stand-ins, so the turrets and bullets passes can bind them while the horde is off.
- `cells_rid() -> RID`
- `damage_rid() -> RID`
- `kinds_rid() -> RID`
- `bins_rid() -> RID`
- `status_rid() -> RID`
- `set_kind(kind: int, bytes: PackedByteArray) -> void`: Render thread, outside a compute list: writes kind *kind*'s record (`kind_bytes()`).
- `is_ready() -> bool`
- `clear() -> void`: Render thread, outside a compute list: every stack gone (new map, kill all).
- `debug_status(area: Rect2i, layer: int = LAYER_GROUND) -> PackedInt32Array`: Debugging only (stalls the GPU): the status words of *area* (clipped to the map) in *layer*, STATUS_WORDS per pixel, row by row.
- `debug_set_status(area: Rect2i, status: int, ticks: int) -> void`: Render thread, outside a compute list, debugging only: every pixel of *area* gets status *status* (ST_* order, StatusCatalog) for *ticks* ticks.
- `debug_push(center: Vector2i, radius: int, ticks: int) -> void`: Render thread, outside a compute list, debugging only: a shockwave like a Charge's (turrets.glsl): every pixel within *radius* of *center* pushes outward, strongly, for *ticks* ticks.
- `clear_stats(bins: bool = true) -> void`: Render thread, outside a compute list: zeroes this tick's counters and, with *bins*, the targeting bins (refilled by the apply pass; empty when the passes don't run). Paused frames keep the bins: nothing moves, and the render pass finds hidden diggers by them.
- `record(list: int, settings: Settings, flow_size: int, cell_px: int, frame: int, dt: float, buildings_block: bool, spawns: Array[SpawnRing], simulate: bool) -> void`: Render thread: records one tick into *list*. *spawns* holds at most MAX_SPAWN_RINGS rings; *simulate* false (paused) only draws the stacks where they are.
- `read_stats(done: Callable) -> void`: Render thread, after the compute list: reads this tick's counters back without stalling; *done* gets (alive, reached core, spawned, killed).
- `debug_cells() -> PackedInt32Array`: Render thread, debugging only (stalls the GPU): every cell, one uint per pixel, layer after layer (ground, air, underground).
- `free_gpu() -> void`
- `static bin_words(size: int) -> int`: Words in the targeting bins buffer of a *size* world: per layer, counts then front pixels.
- `static spawn_layer(kind: int) -> int`: The layer horde kind *kind* spawns in (hspawn_layer in horde_common.glslinc): flyers in the air, diggers underground, the rest on the ground.
- `static kind_for(variant: EnemyVariant) -> int`: The horde kind *variant* comes as: a flyer, a digger, or its element (plain 0, FIRE 1 .. ACID 4).
- `static cap_of(kind: int) -> int`: The most enemies of horde kind *kind* one pixel holds.
- `static kind_color(kind: int) -> Color`: Horde kind *kind*'s color: its element's, saturated so a thin stream still reads (the agents' blend with the Swarm's red came out muddy for frost and electric). Plain is drawn pale grey in the shader.
- `static kind_bytes(variant: EnemyVariant, hp_scale: float) -> PackedByteArray`: One kind's record for the table (HordeKind in horde_common.glslinc): *variant* at the wave's *hp_scale*.
- `static make_stack(count: int, group: int, wound: int) -> int`
- `static count_of(cell: int) -> int`
- `static group_of(cell: int) -> int`
- `static wound_of(cell: int) -> int`
- `static take_damage(cell: int, damage: float, hp: float) -> Vector2i`: What *damage* (HP) does to a stack: the top enemy's wound plus the damage kills one enemy per *hp* it covers, the rest wounds the next one. Returns (new cell, killed); the same maths as take_damage in horde.glsl.
- `static band(rings: Array[SpawnRing], max_stack: int) -> void`: Rings of different kinds round one spot in one tick would fight over the same pixels (the first fills nearly all of them and the next loses what doesn't fit), so each later ring there becomes a band starting where the earlier ones end, sized for its count at its kind's cap (at most *max_stack*). Changes *rings* in place, in order.
- `static spawn_radius(count: int, max_stack: int) -> float`: Radius of a spawn disk for *count* enemies: about half full at *max_stack*.
- `static ring_radius(inner: float, least: float, count: int, max_stack: int) -> float`: Outer radius of a spawn ring from *inner* for *count* enemies: at least *least* wide, wider when the ring would be more than half full at *max_stack*.

## Private methods

`_debug_edit_status`, `_dispatch`, `_with_mode`, `_buffer`, `_image`, `_zero_buffer`, `_push`

## class SpawnRing

Enemies to add round a spot: a ring (a full disk when `inner` is 0) whose open pixels share `count`.

### Properties

- `at: Vector2`
- `radius: float`
- `inner: float`
- `count: int`
- `kind: int`
- `least: float`: The narrowest the ring may be (see `band()`).

### Methods

- `_init(center: Vector2, outer: float, inside: float, how_many: int, horde_kind: int = KIND_PLAIN, least_width: float = 2.0) -> void`

## class Settings

The knobs, copied into each tick's push (GpuWorld sets them from its exports).

### Properties

- `max_stack: int = 255`
- `move_chance: float = 0.6`
- `move_share: float = 0.25`
- `crowd: float = 2.0`
- `jitter: float = 0.6`
- `salvage_scale: float = 1.0`
- `ore_drop_scale: float = 1.0`
- `look: Look = Look.SMOOTH`

## Shaders

`prototype/perf/shaders/horde.glsl`

## Uses

[ElementCatalog](ElementCatalog.md), [EnemyCatalog](EnemyCatalog.md), [EnemyVariant](EnemyVariant.md)

## Used by

[GpuWorld](GpuWorld.md), [Main](Main.md), [ProbeResult](ProbeResult.md)

## Tested by

[ScenarioTest](ScenarioTest.md), [test_horde_cells](test_horde_cells.md), [test_horde_flyer_scenarios](test_horde_flyer_scenarios.md), [test_world_probe](test_world_probe.md)
