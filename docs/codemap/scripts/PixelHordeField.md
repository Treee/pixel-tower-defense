# PixelHordeField

`prototype/pixel_horde/pixel_horde_field.gd` · extends `Node`

Pixel horde prototype, GPU side: every pixel holds a stack of 0..max_stack enemies of one kind (plain or one of five elements), like a rubble pile. Stacks step toward the core one enemy at a time, pile up where blocked, press on walls and burn under flamethrowers. All RenderingDevice work runs on the render thread (RenderingServer.call_on_render_thread); the sim ticks once per physics frame. Shown through `texture`, one texel per pixel.

## Signals

- `tick_read(kills: int, core_hits: int, alive: int, spawned: int, walls_lost: int)`: Totals of one tick, read back from the GPU.
- `gpu_time_measured(gpu_ms: float)`
- `flamers_read(flamers: PackedVector4Array)`: Each flamethrower's HP (x, y, range, hp per slot), read back every few ticks.

## Properties

- `@export world_size: int = 512`: Side of the square map in pixels.
- `@export world_seed: int = 1`
- `@export_range(1, 16) source_count: int = 6`
- `@export core_radius: float = 10.0`
- `@export clear_radius: float = 36.0`
- `@export tunnel_width: float = 8.0`
- `@export source_radius: float = 6.0`
- `@export_range(1, 255) max_stack: int = 8`: Most enemies one pixel can hold (like a rubble pile's cap). At most 255.
- `@export_range(0.0, 1.0) move_chance: float = 0.6`: Chance per tick that a stack sends an enemy on (a full stack; a lone enemy 60% of this).
- `@export crowd: float = 0.15`: How strongly stacks push toward emptier neighbors, per enemy of difference.
- `@export jitter: float = 0.6`: Random wander added to each move choice: 0 = marching lines, 1+ = seething.
- `@export_range(0.0, 1.0) special_share: float = 0.12`: Share of spawns that are specials (fire, frost, lightning, acid, poison in equal parts).
- `@export spawn_rate: float = 20.0`: Enemies per tick over all sources, before surges.
- `@export surge_period: float = 25.0`: Seconds between surge peaks.
- `@export_range(0.0, 1.0) surge_strength: float = 0.8`: 0 = steady stream; 1 = rate swings from 0 to twice the base.
- `@export flame_frac: float = 0.06`: Flame kills flame_flat + flame_frac x stack per tick on a fully lit pixel.
- `@export flame_flat: float = 0.15`
- `@export flamer_range: float = 26.0`
- `@export flamer_hp: float = 100.0`
- `@export flamer_damage: float = 0.05`: HP a flamethrower loses per enemy standing on it per tick.
- `@export max_flamers: int = 64`
- `@export wall_hp: float = 100.0`
- `@export wall_damage: float = 0.01`: HP a wall pixel loses per enemy pressing on it per tick.
- `@export wall_cost: float = 30.0`: Distance-field cost of crossing a wall pixel (a walled-in core is still "reachable").
- `texture: Texture2DRD = Texture2DRD.new()`
- `view_mode: int = 0`: 0 = what it is, 1 = stack height heat map.
- `paused: bool = false`
- `hand_on: bool = false`: Cursor flame (the player's hand-held burner).
- `hand_pos: Vector2 = Vector2.ZERO`
- `hand_radius: float = 8.0`
- `core: Vector2`
- `source_points: PackedVector2Array = PackedVector2Array()`

## Constants

`SHADER: RDShaderFile`, `MODE_GENERATE: int = 0`, `MODE_RELAX: int = 1`, `MODE_PROPOSE: int = 2`, `MODE_ACCEPT: int = 3`, `MODE_APPLY: int = 4`, `MODE_RENDER: int = 5`, `MODE_PAINT: int = 6`, `PAINT_WALL: int = 0`, `PAINT_ERASE: int = 1`, `MAX_SOURCES: int = 16`, `STATS_WORDS: int = 8`, `FLAMERS_READ_TICKS: int = 10`, `TIMESTAMP_START: String = "pixel_horde_start"`, `TIMESTAMP_END: String = "pixel_horde_end"`

## Methods

- `current_spawn_rate() -> float`: Current enemies per tick from all sources (base x surge).
- `regenerate(new_seed: int) -> void`
- `add_flamer(at: Vector2) -> bool`: Places a flamethrower at *at*; returns false when every slot is taken.
- `remove_flamer_near(at: Vector2, reach: float) -> void`: Removes the flamethrower nearest *at* within *reach*.
- `flamers() -> PackedVector4Array`
- `paint_wall(at: Vector2, radius: float) -> void`
- `erase_walls(at: Vector2, radius: float) -> void`
- `debug_wall_ring(radius: float, thickness: float) -> void`: Debug: walls in a ring round the core (open floor only), to test pressure with no way round.
- `debug_census() -> Dictionary`: Debug: enemies per kind over the whole map (index = kind) and stacks per height (index = count). Reads the GPU synchronously: debugging only.

## Private methods

`_ready`, `_exit_tree`, `_process`, `_physics_process`, `_place_sources`, `_base_push`, `_init_gpu`, `_gpu_tick`, `_upload_sources`, `_on_stats_read`, `_on_flamers_read`, `_apply_flamers`, `_report_gpu_time`, `_free_gpu`, `_dispatch`, `_with_mode`, `_buffer`, `_image`, `_zero_buffer`, `_push`

## In scenes and resources

- `prototype/pixel_horde/pixel_horde_prototype.tscn` node `PixelHordeField` (Node)

## Shaders

`prototype/pixel_horde/shaders/pixel_horde.glsl`

## Used by

[pixel_horde_prototype](pixel_horde_prototype.md)
