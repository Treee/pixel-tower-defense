# HordeField

`prototype/horde/horde_field.gd` · extends `Node`

Billion horde prototype, GPU side: the horde as a density field (enemies per pixel) that flows to the core through cave terrain, presses on walls and burns under flamethrowers. All RenderingDevice work runs on the render thread (RenderingServer.call_on_render_thread); the sim ticks once per physics frame. Shown through `texture`.

## Signals

- `tick_read(kills: float, core_hits: float, alive: float, spawned: float, walls_lost: int)`: Totals of one tick, read back from the GPU.
- `gpu_time_measured(gpu_ms: float)`
- `flamers_read(flamers: PackedVector4Array)`: Each flamethrower's HP (x, y, range, hp per slot), read back every few ticks.

## Properties

- `@export world_size: int = 512`: Side of the square map in sim pixels (try 512 and 2048).
- `@export_range(1, 8) render_scale: int = 4`: Render pixels per sim pixel: room to draw a creature inside each pixel.
- `@export world_seed: int = 1`
- `@export_range(1, 16) source_count: int = 6`
- `@export core_radius: float = 10.0`
- `@export clear_radius: float = 36.0`
- `@export tunnel_width: float = 8.0`
- `@export source_radius: float = 6.0`
- `@export pressure: float = 0.05`: How strongly density pushes the horde apart (sideways spread, piling up behind walls).
- `@export flow_rate: float = 0.25`: Share of a pixel's horde that can move per tick on a slope of 1.
- `@export relax_per_tick: int = 8`: Distance-field steps per tick (it tracks walls appearing and breaking).
- `@export spawn_rate: float = 600.0`: Enemies per tick over all sources, before surges.
- `@export surge_period: float = 25.0`: Seconds between surge peaks.
- `@export_range(0.0, 1.0) surge_strength: float = 0.8`: 0 = steady stream; 1 = rate swings from 0 to twice the base.
- `@export flame_frac: float = 0.06`: Flame removes flame_flat + flame_frac x density per tick from a fully lit pixel.
- `@export flame_flat: float = 0.5`
- `@export flamer_range: float = 26.0`
- `@export flamer_hp: float = 100.0`
- `@export flamer_damage: float = 0.002`: HP a flamethrower loses per enemy standing on it per tick.
- `@export max_flamers: int = 64`
- `@export wall_hp: float = 100.0`
- `@export wall_damage: float = 0.0005`: HP a wall pixel loses per enemy pressing on it per tick.
- `@export wall_cost: float = 30.0`: Distance-field cost of crossing a wall pixel (a walled-in core is still "reachable").
- `@export creature_size: float = 2.0`: Sim pixels per creature.
- `texture: Texture2DRD = Texture2DRD.new()`
- `view_mode: int = 0`: 0 = creatures, 1 = density heat map.
- `paused: bool = false`
- `hand_on: bool = false`: Cursor flame (the player's hand-held burner).
- `hand_pos: Vector2 = Vector2.ZERO`
- `hand_radius: float = 8.0`
- `core: Vector2`
- `source_points: PackedVector2Array = PackedVector2Array()`

## Constants

`SHADER: RDShaderFile`, `MODE_GENERATE: int = 0`, `MODE_RELAX: int = 1`, `MODE_FLUX: int = 2`, `MODE_GATHER: int = 3`, `MODE_RENDER: int = 4`, `MODE_PAINT: int = 5`, `PAINT_WALL: int = 0`, `PAINT_ERASE: int = 1`, `MAX_SOURCES: int = 16`, `STATS_WORDS: int = 8`, `FLAMERS_READ_TICKS: int = 10`, `TIMESTAMP_START: String = "horde_start"`, `TIMESTAMP_END: String = "horde_end"`

## Methods

- `current_spawn_rate() -> float`: Current enemies per tick from all sources (base x surge).
- `regenerate(new_seed: int) -> void`
- `add_flamer(at: Vector2) -> bool`: Places a flamethrower at *at*; returns false when every slot is taken.
- `remove_flamer_near(at: Vector2, reach: float) -> void`: Removes the flamethrower nearest *at* within *reach*.
- `debug_wall_ring(radius: float, thickness: float) -> void`: Debug: walls in a ring round the core (open floor only), to test pressure with no way round.
- `debug_sample(cell: Vector2i, reach: int = 1) -> Dictionary`: Debug: solid, density and distance in a square of side 2 * *reach* + 1 round *cell* (rows top to bottom). Reads the GPU synchronously: debugging only.
- `flamers() -> PackedVector4Array`
- `paint_wall(at: Vector2, radius: float) -> void`
- `erase_walls(at: Vector2, radius: float) -> void`

## Private methods

`_ready`, `_exit_tree`, `_process`, `_physics_process`, `_place_sources`, `_base_push`, `_init_gpu`, `_gpu_tick`, `_upload_sources`, `_on_stats_read`, `_on_flamers_read`, `_apply_flamers`, `_report_gpu_time`, `_free_gpu`, `_dispatch`, `_with_mode`, `_buffer`, `_image`, `_zero_buffer`, `_push`

## In scenes and resources

- `prototype/horde/horde_prototype.tscn` node `HordeField` (Node)

## Shaders

`prototype/horde/shaders/horde.glsl`

## Used by

[horde_prototype](horde_prototype.md)
