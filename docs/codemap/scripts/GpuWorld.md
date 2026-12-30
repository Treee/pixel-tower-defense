# GpuWorld

`prototype/perf/gpu_world.gd` · extends `Node`

Owns the GPU pixel world: material sim, flow field, enemy agents and turrets, all in compute shaders on the main RenderingDevice. The result is exposed as `texture`.

All RenderingDevice work runs on the render thread (RenderingServer.call_on_render_thread), so each tick's inputs are passed in as a [GpuWorld.TickInput] rather than shared variables.

## Signals

- `gpu_time_measured(gpu_ms: float)`: Emitted (on the main thread) with the GPU time of the last simulation tick, in ms.
- `tick_stats(core_damage: int, kills: int, rubble: int, alive: int, ore: int, acid_ate: int)`: Emitted (on the main thread) with one tick's counters, read back from the GPU a frame or two later: core damage dealt, agents killed, rubble collected, agents alive.
- `visibility_read(data: PackedByteArray)`: Emitted (on the main thread) with a copy of the fog picture each time a new one is swapped in: one 32-bit value per world pixel, bit 0 = ground visible, bit 1 = air visible. Empty when fog of war is off.
- `masks_read(data: PackedByteArray)`: About once a second (MASKS_READ_TICKS), with or without fog: the world masks, one byte per pixel of bits worked out on the GPU (shaders/masks.glsl; see WorldMasks). Placement checks them for rock, so buildings may go into fog but not into stone (user, 2026-12-15), with one byte per spot instead of a building's 25 pixels.
- `flow_read(dist: PackedFloat32Array)`: After request_flow_read(): the ground enemies' distance-to-core field (the true route, not the alternates), one float per flow cell (flow_size()² of them, row by row; INF_DIST where no path leads). Read without stalling, a tick or two after the request.
- `sight_read(data: PackedByteArray)`: The real fog picture, also while fog_of_war is off (then visibility_read says "all visible" but the bot still needs to see where rock stops sight to find the tunnel mouths). Only computed with fog off while something listens.
- `enemies_hit(heat: Dictionary[Vector2, float])`: Where enemies took damage in the last tick: cell center (world px) -> HP of damage, summed per HEAT_CELL cell (only cells that saw any). The activity map's heat.
- `drops_seen(drops: Dictionary[Vector2, float])`: Every DROPS_EVERY ticks: units of loose rubble and ore bits lying outside the core's pickup, cell center -> units, per HEAT_CELL cell (only cells holding any). The bot's drops map.
- `rock_broken(cells: Dictionary[Vector2, float])`: Rock the player's turrets and blasts broke since the last report (about four times a second): cell center -> pixels weighted by hardness (ROCK_NOISE_* in common.glslinc), per HEAT_CELL cell (only cells that saw any). Main turns it into noise.
- `ammo_read(levels: PackedVector4Array)`: Emitted (on the main thread) every few ticks with each slot's stores (x = ammo, or a transmitter's rubble; y = a transmitter's ore; z = a turret's XP; w = the building's wear, damage taken from enemies), including deliveries and repairs the GPU hadn't seen yet when it was read (so the CPU doesn't send them twice).
- `dark_read(seconds: PackedFloat32Array)`: Emitted (on the main thread) with the ammo read: for each slot, the seconds it stays dark after an electric enemy's EMP (0 = working).
- `element_shots_read(shots: PackedFloat32Array)`: Emitted (on the main thread) with the ammo read: each slot's element charges (a refinery's aura; see `add_element_shots()`), including charges sent that the GPU hadn't seen yet.
- `map_saved(path: String, ok: bool)`: A map file was written by `save_map()` (*ok* false if it failed).
- `structures_reported(destroyed: int, placed: Dictionary[int, Vector2])`: Enemy buildings changed on the GPU this tick: *destroyed* has a bit per structure slot killed (nests 0-7, dens 8-23), and *placed* maps each newly placed slot to where it went.
- `structures_hit(hit: int)`: Enemy buildings took damage this tick: *hit* has a bit per structure slot (as above).
- `structures_open(open: int)`: Which enemy buildings have a path to the core changed: *open* has a bit per structure slot (as above). One sealed in its pocket stays dormant (user, 2026-12-17).
- `essence_collected(units: int)`: Transmitters (or the core) picked up *units* of essence shards this tick.
- `boss_ended(slot: int, reached_core: bool, hp_left: float)`: A boss in variant table *slot* (variant_in_slot) ended: it died, or it reached the core (*reached_core*) with *hp_left* HP.
- `probe_read(result: ProbeResult)`: Every tick while `probing`: what lies under `probe_at` (the world cell, the nearest visible enemy) and how the enemy `probe_follow` is doing.
- `horde_read(alive: int, core_hits: int, spawned: int, killed: int)`: The pixel horde's counters of one tick (pixel_horde on): enemies alive, enemies that reached the core, enemies spawned, enemies killed.

## Properties

- `@export world_size: int = 1024`
- `@export cell_px: int = 4`: World pixels per flow-field cell (each side).
- `@export max_agents: int = 1048576`: Agent buffer capacity; the active count can change up to this without reallocating.
- `@export relax_iterations: int = 16`: Flow-field relaxation steps per frame (even, so the result ends in buffer A).
- `@export routes_from_alive: int = 300`: Alternate routes (user, 2026-12-15): with this many enemies alive, ROUTE_FIELDS more fields to the core are relaxed from the same cost map warped by seeded noise (a new seed each wave), and ground enemies split between them and the true field, so big waves take several routes. They switch off again below 70% of it. 0 = never.
- `@export_range(0.0, 4.0, 0.1) route_warp: float = 1.5`: How strongly the noise bends the alternate routes (a cell costs up to 1 + this times more).
- `@export world_seed: int = 1`
- `@export max_turrets: int = 131072`: Building slots the GPU holds (turrets and every other building share them): the cap on buildings in a run (Buildings refuses past it). 131072 leaves room for the 100k-turret goal (2026-12-23); each slot costs about 112 bytes of GPU memory.
- `@export bin_px: int = 16`: Spatial grid bin size in world pixels (each side), for turret targeting.
- `@export bin_cap: int = 16`: Agents stored per bin; extra agents in a crowded bin are skipped for targeting that tick.
- `@export noise_scale: float = 64.0`: World pixels per noise feature (bigger = larger rock and pond patches).
- `@export core_radius: float = 10.0`
- `@export clear_radius: float = 48.0`: Terrain is cleared within this distance of the core at generation.
- `@export collect_radius: float = 0.0`: Rubble within this distance of the core is collected automatically (outlined on the map). 0 = none (perf test).
- `@export collect_rate: float = 0.02`: Chance per tick that one rubble pixel inside the collect radius is collected.
- `@export salvage_scale: float = 1.0`: Debris efficiency: share of a kill's rubble that drops (the game sets it from its upgrade).
- `@export ore_drop_scale: float = 1.0`: Multiplies each enemy kind's chance to drop one ore when killed (EnemyCatalog.ORE_DROP).
- `@export siphon_rate: float = 10.0`: Units of loose debris (rubble, and separately ore bits) each transmitter siphons per second from the piles in its reach; a pile shrinks a few units at a time.
- `sight_scale: float = 1.0`: Multiplies every building's and the core's sight (Sight range upgrade).
- `eye_bonus: float = 0.0`: Levels added to every viewer's eye height (Mast height upgrade).
- `store_scale: float = 1.0`: Upgrade multipliers for every transmitter: store size (Store size) and siphon pace (Pickup speed).
- `pickup_speed_scale: float = 1.0`
- `turret_damage_scale: Array[float] = [1.0, 1.0, 1.0, 1.0, 1.0]`: Combat upgrade multipliers per turret kind (gun, rail, mortar, pulse, flame): damage (the mortar: blast radius), fire rate and range.
- `magazine_scale: float = 1.0`: Magazine size upgrade: every turret holds this many times its magazine (BuildingCatalog).
- `turret_rate_scale: Array[float] = [1.0, 1.0, 1.0, 1.0, 1.0]`
- `turret_range_scale: Array[float] = [1.0, 1.0, 1.0, 1.0, 1.0]`
- `@export terrain: TerrainSettings = TerrainSettings.new()`: Height map generator settings (hills, cliffs, canyons, water).
- `@export dig_rate: float = 0.15`: Levels an explosion digs per sim pass (limited by `TerrainSettings.dig_limit`).
- `@export show_contours: bool = false`: Draw a contour line at every tier of height (a debug view, off by default: the lit terrain shows height on its own; DESIGN.md "Terrain depth").
- `@export core_color: Color = Color(0.3, 0.9, 1.0)`: The core's color (the player picks it in Settings: Preferences.core_color); its night glow is a paler shade of it.
- `@export line_of_sight: bool = true`: Guns and railguns can't shoot through hills. Off = they see through them (for perf tests).
- `@export fog_of_war: bool = true`: Off = the whole map is visible.
- `@export hide_unexplored: bool = false`: On = ground never seen is black until explored. Off (default) = the map is known: ground out of sight shows dim (as last seen, or as it is if never seen) and only sight shows enemies. In the game, change it through Main.set_undiscovered_black, so the UI keeps quiet about it too.
- `@export core_sight: float = 40.0`: How far the core sees, in world pixels.
- `@export core_eye: float = 3.0`: Height of the core's eye above the ground, in levels (turrets use EYE_HEIGHT, 1 level).
- `@export_range(1, 120) fog_rounds: int = 30`: Sim ticks per full visibility update: each tick handles 1/fog_rounds of the viewers, and the finished picture is swapped in after the last turn. Enemies are checked against the picture every tick, so a slow update only delays changes to it (a new turret, a crater). Measured with 8,000 turrets: 6 ticks ~1.5 ms per tick, 12 ~0.7 ms, 30 ~0.3 ms.
- `@export agent_speed_scale: float = 1.0`
- `@export auto_respawn: bool = true`: Perf-test mode: every dead agent respawns immediately. Off = agents spawn only through `queue_spawns()`.
- `@export use_turret_spiral: bool = true`: Perf-test mode: `turret_count` turrets on a spiral. Off = turrets from `set_turret()`.
- `@export_range(-1, 3) spiral_kind: int = -1`: Perf spiral: every turret this kind (0 Riveter, 1 Drill, 2 Charge, 3 Emitter); -1 mixes them.
- `@export time_passes: bool = false`: Perf: time some passes on their own (pass_ms). Splits the tick's compute list at each, which costs a little itself.
- `pass_ms: Dictionary[String, float] = {}`: With time_passes: GPU ms of the horde, turrets, bullets, canopy and light (light map + light) passes, averaged over about a second.
- `@export bullets: bool = false`: Prototype (2026-12-21): guns fire flying bullets (bullets.glsl) instead of hitting at once.
- `@export hazard_scale: float = 1.0`: Multiplies fire and acid damage to buildings; set from each wave's HP scale (set_variants).
- `@export pixel_horde: bool = false`: The pixel horde (docs/pixel_horde_plan.md): enemies as per-pixel stacks flowing to the core. Its passes only run while stacks are alive, so an empty horde costs nothing.
- `@export_range(1, 255) horde_max_stack: int = 255`: Most enemies one pixel holds (plain kind).
- `@export_range(0.0, 1.0) horde_move_chance: float = 0.6`: Chance per tick a full stack moves (a lone enemy 60% of this).
- `@export_range(0.01, 1.0) horde_move_share: float = 0.25`: Share of a stack that goes when it moves (at least one enemy).
- `@export horde_crowd: float = 2.0`: Pull toward emptier pixels: pixels of path per full stack of difference.
- `@export horde_jitter: float = 0.6`: Random wander added to each move choice, in pixels of path: 0 = marching lines.
- `@export horde_look: HordeLayer.Look = HordeLayer.Look.SMOOTH`: How the dense part of the horde looks (user, 2026-12-21: wants to see both): smooth brightness by count, or textured bodies jostling. Debug panel: "Horde look".
- `horde_alive: int = 0`: Enemies in horde stacks, from the last readback.
- `boss_slots: int = 0`: Variant table slots holding a living boss at the last readback (a bit per slot).
- `horde_spawned_total: int = 0`: Running totals since the map was made: horde enemies spawned, that reached the core and killed (spawned = alive + core + killed).
- `horde_core_total: int = 0`
- `horde_killed_total: int = 0`
- `@export lighting: bool = false`: Light the world with the sun or moon (light.glsl): raised rock, shadows, normals, shine. Off = the flat look with simple hill shading.
- `@export light_relief: float = 1.0`: Terrain height levels to world pixels of height when lighting (more = steeper-looking hills).
- `@export rock_height: float = 4.0`: How tall stone and ore stand above the ground, in world pixels.
- `@export_range(0.0, 1.0) shadow_strength: float = 0.8`: How dark shadows are: 0 none, 1 only sky light left.
- `@export_range(0.0, 1.0) occlusion_strength: float = 0.5`: How much nearby taller surfaces darken the ground.
- `@export terrain_depth: bool = true`: Terrain depth (user, 2026-12-23; DESIGN.md "Terrain depth"): the lit land's wide slope shading, valleys, hill shadows and terraces. Off = the lighting from before (for comparing looks and measuring the cost).
- `@export_range(0.0, 20.0) terrain_shading: float = 5.0`: How many times steeper the land's slopes look in the light than they are, measured a few px wide, so gentle hills and ramps read (1 = true slope only).
- `@export_range(0.0, 1.0) valley_shade: float = 0.35`: How much less sky light valleys get (ground below the land about 12 px around it).
- `@export_range(0.0, 72.0) hill_shadow_reach: float = 48.0`: How far hills and cliffs cast their shadows, in world pixels (0 = only short near shadows).
- `@export fire_light: float = 7.0`: How brightly fire, acid, blasts and beams light their surroundings at night.
- `@export_range(0.0, 1.0) fire_light_by_day: float = 0.25`: Share of that light by day.
- `light_direction: Vector3 = Vector3(-0.3, -0.5, 0.8)`: Toward the light (x east, y south, z up); set by a day cycle through `set_light()`.
- `light_color: Color = Color(1.0, 0.96, 0.86, 0.75)`: The light's color; alpha is its strength.
- `ambient_light: Color = Color(0.42, 0.42, 0.48)`
- `building_glow: Color = Color(1.0, 0.78, 0.5, 0.0)`: Buildings' own glow (rgb; alpha = strength, 0 by day): lights their bodies and the ground around them.
- `night_share: float = 0.0`: 0 by day, 1 at night (set_light): scales fire light between fire_light_by_day and full.
- `@export canopies: bool = true`: Tree crowns over the world (canopy.glsl; surface world phase 4): drawn over enemies, see-through round enemies, buildings and the cursor. Looks only.
- `@export canopy_cursor_radius: float = 14.0`: How far round the cursor crowns clear, in world px (0 = they don't).
- `@export_range(0.0, 1.0) cloud_shadows: float = 0.3`: How much sunlight drifting cloud shadows take away (0 = none). Needs lighting.
- `texture: Texture2DRD = Texture2DRD.new()`: Displays the world colors; assign to a Sprite2D or TextureRect.
- `memory_texture: Texture2DRD = Texture2DRD.new()`: The terrain as last seen: alpha 1 where the ground was ever in sight, 0 where it never was.
- `agent_count: int = 10000`
- `turret_count: int = 0`
- `show_flow: bool = false`
- `paused: bool = false`: While paused the world stops simulating and drawing (e.g. after the core is destroyed).
- `frozen: bool = false`: While frozen (the player paused the game) the sim stops but the world is still drawn, so new buildings, moves and placement previews show.
- `link_range: float = 24.0`: Transmitters' link range (set by the game): the radius shown when placing one and the circle each picks up piles in (extract.glsl).
- `probing: bool = false`: The world probe (shaders/probe.glsl): while `probing`, each tick looks at `probe_at` (world px) and reports through `probe_read`.
- `probe_at: Vector2 = Vector2.ZERO`
- `probe_follow: int = -1`: An enemy (agent index) the probe reports on each tick wherever it is, or -1.
- `probe_reach: float = 2.5`: How far past an enemy's body edge the cursor may be and still hover it, in world px.
- `spawn_mode: SpawnMode = SpawnMode.SITES`
- `spawn_at: Vector2 = Vector2.ZERO`
- `spawn_sites: PackedFloat32Array = PackedFloat32Array()`: The current wave's spawn sites: up to 3 directions from the core in radians (WavePlan.sites).
- `cave_layout: CaveLayout = null`: The underground world's plan when terrain.caves (null otherwise): made with the map, it holds the pockets nests and dens go into.
- `surface_layout: SurfaceLayout = null`: The surface world's plan when terrain.surface_biomes (null otherwise): biome regions and the clearings nests and dens go into.
- `open_structures: int = 0`: Structures with a path to the core at the last report (bits per slot, see structures_open).
- `structure_positions: Dictionary[int, Vector2] = {}`: Nests' and dens' positions by structure slot, as the GPU placed them.

## Constants

- `VENT_RADIUS: float = 2.5`: A vent is 5 px across. Mirrors VENT_RADIUS in deco.glslinc.
- `VENT_TAP_RADIUS: float = 9.0`: How far round a vent an extractor drains its sealed pocket, in px (the generator's floor pockets reach 7), and how far the gas of a wrecked one reaches at first.
- `DEN_HINT_RADIUS: float = 22.0`: How far the cracks round a sleeping den reach, in px (pockets.glsl MODE_DEN).
- `LIGHT_MAP_CELL: int = 4`: World pixels per light map cell (CELL in light_map.glsl).
- `AGENT_STATUS_WORDS: int = 8`: Enemy status words per agent (AGENT_STATUS_WORDS in common.glslinc): a tick count per StatusCatalog status, then this tick's push (x, y).
- `REPORT_BYTES: int = 24`: Bytes the turrets pass reports per slot: vec4(ammo, ore, xp, wear), element charges, seconds left dark (Report in turrets.glsl; each part is its own block).
- `MODE_OFFSET: int = 20`: Byte offsets in a turret record (see turret_common.glslinc): the two stores (ammo, ore) side by side, then their pending deliveries side by side.
- `WEAR_OFFSET: int = 52`: A building's wear (damage taken) and the wear that wrecks it.
- `XP_OFFSET: int = 60`: A turret's XP (damage dealt). After it (64-79): the Drill's held target and ramp, the element its shots carry, its element charges, the charges delivered this tick and the end of the Drill's beam (then padding to 96); set_turret leaves target, ramp and beam zero.
- `BLAST_SLOTS: int = 128`: Entries in the mortar blast ring (BLAST_SLOTS in common.glslinc).
- `BOSS_SLOTS: int = 16`: Bosses' own target list after the bin counts: a count plus this many agent indexes (BOSS_SLOTS in common.glslinc).
- `DEBRIS_SLOTS: int = 16384`: Flying debris particles in the ring (DEBRIS_SLOTS in common.glslinc), 32 bytes each.
- `BULLET_SLOTS: int = 65536`: Bullets in flight at most (a ring: past this the oldest are overwritten). Kept in step with BULLET_SLOTS and the Bullet record in common.glslinc.
- `VARIANT_SLOTS: int = 52`: The enemy variant table's spawnable slots (VARIANT_SLOTS in common.glslinc): two waves' worth (WAVE_SLOTS), then the dens' hordes, DEN_GROUPS groups of DEN_GROUP_SIZE variants, then one boss slot per den (DEN_BOSS_BASE + den index), then WAVE_BOSS_SLOTS slots the waves' bosses take in turn (WAVE_BOSS_BASE: a slow boss outlives its wave's half of the table).
- `VARIANT_HEADER: int = VARIANT_SLOTS * 4`: Bytes before the first variant record: the spawn count per slot (a multiple of 16).
- `STRUCTURE_SLOTS: int = 24`: Enemy buildings (STRUCTURE_SLOTS in common.glslinc): the first agents are reserved for them, nests in 0 to NEST_SLOTS - 1 and dens after; structure i's record sits after the spawnable slots, at VARIANT_SLOTS + i.
- `MAX_CAVE_SHAPES: int = 4096`: Most shapes in the underground world's plan (CaveLayout) the generator carves.
- `MAX_SURFACE_SITES: int = 64`: Most nest and den clearings in the surface world's plan (SurfaceLayout), and the smallest region size the regions buffer is made for (TerrainSettings.region_size's lower end).
- `VF_DEN: int = 8`: Den flags in a structure record (VF_DEN, VF_AWAKE, VF_EMPTY in common.glslinc).
- `VF_EMPTY: int = 32`: An empty den: drawn as a shell, never targeted.
- `VF_NEST: int = 4`: The nest flag in a variant record (VF_NEST in common.glslinc).
- `VF_FRONT: int = VF_NEST | VF_EMPTY`: A front (see place_front): a nest that is "empty", so it is never drawn (is_front in common.glslinc).
- `NEST_COLOR: Color = Color(0.55, 0.22, 0.5)`: How enemy buildings look: their body color (variant record).
- `HORDE_NEST_RING: float = 5.0`: How wide the ring round a nest or den is that its horde enemies pour out into (NEST_RING in agents.glsl), in px.
- `AMMO_READ_TICKS: int = 6`: Sim ticks between ammo readbacks.
- `MAX_TICKS_PER_FRAME: int = 4`: Most sim ticks one physics frame may run (3x game speed needs 3).
- `MAX_GROUPS: int = 65535`: Most workgroups one dispatch may have along an axis that every Vulkan device supports.
- `SLOT_GROUP_ROW: int = 4096`: Groups per row for passes that run one workgroup per building slot (see _slot_groups).
- `MAX_PAINTS: int = 131072`: Most brush strokes one tick paints (ivec2 centers on the GPU); the rest wait for the next tick. Every placed building clears its ground with one, so it matches the largest base.
- `TURRET_NONE: int = 255`: Turret kind value that marks an empty slot (matches T_NONE in turret_common.glslinc).
- `STATS_COUNT: int = 15 + STRUCTURE_SLOTS * 2 + STAT_BOSS_END_MAX * 2`: Per-tick counters (see Stats in agents.glsl): 7 plain ones, nests destroyed and placed, a position per nest slot, structures hit, structures open (STAT_STRUCTURES_* in common.glslinc), essence picked up (STAT_ESSENCE), the living bosses' slots (STAT_BOSS_ALIVE) and the bosses that ended this tick (STAT_BOSS_ENDS).
- `STAT_OPEN_WRITTEN: int = 1 << 31`: Set in the open word when the sim wrote it (not on paused frames).
- `HEAT_CELL: int = 16`: Activity heat cells (px, each side) after the counters: damage enemies took there this tick (HEAT_CELL in common.glslinc). Read back with the stats as enemies_hit.
- `ROCK_READ_TICKS: int = 15`: Ticks between rock_broken reports (the rock cells add up on the GPU in between).
- `PREVIEW_NONE: int = 0`: Preview modes (match preview_mode in world_render.glsl).
- `MAX_TURRET_SIGHT: float = 110.0`: Largest turret sight radius any setup uses (T_SIGHT in turret_common.glslinc); sizes the rays per viewer in the fog pass.
- `VIS_ALL: int = 3`: Fog visibility bits: ground and air visible.
- `SETTLE_FLOW_PASSES: int = 2`: Relax passes per flow cell of the map's width on a new map (even; a pass carries the field one cell on, and routes wind).

Also: `MASKS_READ_TICKS: int = 60`, `SHADER_GENERATE: RDShaderFile`, `SHADER_STEP: RDShaderFile`, `SHADER_RENDER: RDShaderFile`, `SHADER_COST: RDShaderFile`, `SHADER_RELAX: RDShaderFile`, `SHADER_AGENTS: RDShaderFile`, `SHADER_PAINT: RDShaderFile = preload("res://prototype/perf/shaders/paint.glsl")`, `SHADER_MARK: RDShaderFile = preload("res://prototype/perf/shaders/mark.glsl")`, `SHADER_TURRET_INIT: RDShaderFile`, `SHADER_TURRETS: RDShaderFile`, `SHADER_COLLECT: RDShaderFile`, `SHADER_EXTRACT: RDShaderFile`, `SHADER_FOG: RDShaderFile`, `SHADER_DEBRIS: RDShaderFile`, `SHADER_OCCUPANCY: RDShaderFile`, `SHADER_MASKS: RDShaderFile = preload("res://prototype/perf/shaders/masks.glsl")`, `SHADER_LIGHT: RDShaderFile = preload("res://prototype/perf/shaders/light.glsl")`, `SHADER_LIGHT_MAP: RDShaderFile`, `SHADER_PROBE: RDShaderFile = preload("res://prototype/perf/shaders/probe.glsl")`, `SHADER_BULLETS: RDShaderFile`, `SHADER_CANOPY: RDShaderFile`, `CANOPY_BUILD: int = 0`, `CANOPY_REVEAL: int = 1`, `CANOPY_DRAW: int = 2`, `CANOPY_REVEAL_CELL: int = 4`, `SHADER_POCKETS: RDShaderFile`, `POCKETS_BURST: int = 0`, `POCKETS_DEN: int = 1`, `POCKETS_STAMP: int = 2`, `POCKETS_TAP: int = 3`, `POCKETS_RELEASE: int = 4`, `POCKET_TICKS: int = 2`, `VENT_BURST_RADIUS: float = 6.0`, `AGENT_BYTES: int = 32`, `TURRET_BYTES: int = 96`, `STORES_OFFSET: int = 32`, `ADDS_OFFSET: int = 40`, `MAGAZINE_OFFSET: int = 48`, `MAX_HP_OFFSET: int = 56`, `ELEMENT_OFFSET: int = 72`, `ELEMENT_SHOTS_OFFSET: int = 76`, `ELEMENT_ADD_OFFSET: int = 80`, `BULLET_BYTES: int = 32`, `WAVE_SLOTS: int = 20`, `DEN_GROUPS: int = 4`, `DEN_GROUP_SIZE: int = 3`, `DEN_BOSS_BASE: int = WAVE_SLOTS + DEN_GROUPS * DEN_GROUP_SIZE`, `VARIANTS_PER_WAVE: int = 10`, `WAVE_BOSS_BASE: int = DEN_BOSS_BASE + DEN_SLOTS`, `WAVE_BOSS_SLOTS: int = 4`, `VARIANT_BYTES: int = 64`, `NEST_SLOTS: int = 8`, `DEN_SLOTS: int = STRUCTURE_SLOTS - NEST_SLOTS`, `MIN_REGION_SIZE: float = 48.0`, `VF_AWAKE: int = 16`, `DEN_COLOR: Color = Color(0.42, 0.3, 0.22)`, `DEN_EMPTY_COLOR: Color = Color(0.3, 0.28, 0.27)`, `INF_DIST: float = 1.0e9`, `TIMESTAMP_START: String = "pixel_world_start"`, `TIMESTAMP_END: String = "pixel_world_end"`, `TIMESTAMP_TURRETS: String = "pixel_world_turrets"`, `TIMESTAMP_BULLETS: String = "pixel_world_bullets"`, `TIMESTAMP_LIGHT: String = "pixel_world_light"`, `TIMESTAMP_LIGHT_END: String = "pixel_world_light_end"`, `TIMESTAMP_CANOPY: String = "pixel_world_canopy"`, `TIMESTAMP_HORDE: String = "pixel_world_horde"`, `TIMESTAMP_HORDE_END: String = "pixel_world_horde_end"`, `STAT_STRUCTURES_HIT: int = 9 + STRUCTURE_SLOTS * 2`, `STAT_STRUCTURES_OPEN: int = 10 + STRUCTURE_SLOTS * 2`, `STAT_ESSENCE: int = 11 + STRUCTURE_SLOTS * 2`, `STAT_BOSS_ALIVE: int = 12 + STRUCTURE_SLOTS * 2`, `STAT_BOSS_ENDS: int = 14 + STRUCTURE_SLOTS * 2`, `STAT_BOSS_END_MAX: int = 4`, `PREVIEW_SIGHT: int = 1`, `PREVIEW_LOBBED: int = 2`, `PREVIEW_FLAT: int = 3`, `NEST_SETTLE_TICKS: int = 120`, `ROUTE_FIELDS: int = 2`

## Enums

- `SpawnMode { SITES, EDGES, POINT }`: Where queued spawns appear (agents.glsl spawn_mode): the wave's sites (out in the land beyond the cocoon, on ground no building sees; see set_spawn_sites), the map edges, or around `spawn_at`.

## Methods

- `debug_living_agents(limit: int = 64) -> Array[Vector3]`: Debug, for playtests: up to *limit* living agents as (x, y, kind). Reads the agent buffer back synchronously, which stalls the GPU: never call it during normal play.
- `debug_variant_counts() -> Dictionary[int, String]`: Living agents per variant slot, as "slot: count, average HP" (sync readback; playtests only).
- `debug_materials(area: Rect2i) -> PackedByteArray`: The material of every cell in *area* (world px, clipped to the world), row by row (sync readback of the whole world; tests and playtests only).
- `debug_biomes(area: Rect2i) -> PackedByteArray`: Each pixel's biome id in *area* (BiomeCatalog; CLASSIC off the surface world), row by row (sync readback: tests and debugging only).
- `debug_set_heights(heights: PackedByteArray) -> void`: Tests: replaces the whole height map with *heights* on the next tick, materials left as they are. The bytes are the rg32f height image, row by row: per pixel the height in levels (r) and the dig floor (g), as two floats.
- `debug_stamp_pocket(center: Vector2, radius: float, explosive: bool) -> void`: Tests: makes every pixel within *radius* of *center* a sealed hazard pocket of explosive gas (*explosive*) or poison gas, whatever lies there (paint stone first for a pocket in rock). Applied after this tick's paints.
- `place_vent(cell: Vector2i, gas: VentSpot.Gas, pocket_radius: float = 0.0) -> void`: Puts a vent of *gas* with its middle on pixel *cell*, over a sealed pocket of *pocket_radius* px (0 = none). It leaks for good, and only an extractor can be built on it. In rock it stays sealed until dug open. Applied after this tick's map and paints.
- `tap_vent(at: Vector2, gas: VentSpot.Gas) -> void`: An extractor was finished on the vent of *gas* at *at*: the sealed pocket round it drains without bursting. (The leak stops by itself while a building stands on the vent.)
- `burst_vent(at: Vector2, gas: VentSpot.Gas) -> void`: The extractor on the vent of *gas* at *at* was wrecked: a burst of the gas fills the open ground round it, and fades like what a vent leaks.
- `debug_deco_spots(kinds: Array[int], cell: int = 32) -> Array[Vector2i]`: Where deco of *kinds* lies: the middle of each *cell* px square holding any, nearest the core first (sync readback: tests and playtests only, e.g. to find pockets).
- `debug_deco(area: Rect2i) -> PackedByteArray`: Each pixel's floor decoration in *area* (DecoCatalog: kind in bits 0-4, variant in 5-7), row by row (sync readback: tests and debugging only).
- `debug_canopy_share(area: Rect2i, biome: int = -1) -> float`: Share of the pixels in *area* under a tree crown (whose trunk still stands), only counting pixels of *biome* when it is 0 or more (sync readback: tests and playtests only).
- `debug_rock_wear(area: Rect2i) -> float`: Damage the stone and ore in *area* has taken, in rock hit points (each cell's life byte is its share of ROCK_WEAR_UNITS worn, of its hardness's hit points; sync readback, tests only).
- `debug_glow(area: Rect2i) -> PackedInt32Array`: How bright each pixel in *area* is drawn by something that glows (beams, bullets, pulse rings: TAG_GLOW in common.glslinc), red + green + blue, 0-765; 0 = not glowing. Row by row, before lighting (sync readback, tests only).
- `debug_cells(area: Rect2i) -> PackedInt32Array`: The raw cell values in *area* (clipped to the map), row by row (sync readback, tests only): material in bits 0-7, life 8-15, shade 16-23, mark 24, hardness 25-26.
- `debug_debris_totals() -> Dictionary[String, int]`: Debris on the ground: rubble and ore-bit pixels, the units they hold, and the biggest pile (sync readback of the whole world; playtests only).
- `debug_bullet_count() -> int`: Bullets in flight (sync readback; perf tests and playtests only).
- `paint(center: Vector2i, radius: int, material: int) -> void`: Queues a filled circle of *material* (a PixelMaterial id) at world pixel *center*.
- `mark(cells: Rect2i, on: bool) -> void`: Queues marking the stone and ore in *cells* for mining (*on*) or clearing the marks there. Turrets dig only marked cells (when nothing else needs shooting).
- `queue_spawns(counts: Array[int]) -> void`: Lets more dead agents respawn at the map edges (when not auto-respawning): *counts* holds how many of each EnemyCatalog kind. Plain Swarm goes into the pixel horde instead (see `routes_to_horde()`), round the wave's site nests (or `spawn_at` in SpawnMode.POINT).
- `set_variants(variants: Array[EnemyVariant], hp_scale: float, wave: int) -> void`: Loads a wave's enemy variants into the table: *counts* in queue_spawns then index these. Waves alternate between the table's two halves, so stragglers of the last wave keep their own variant; a wave's boss takes the next of the WAVE_BOSS_SLOTS boss slots instead, so a slow boss still walking two waves later keeps its record (2026-12-23).
- `set_spawn_sites(sites: PackedFloat32Array, nests: PackedInt32Array = PackedInt32Array()) -> void`: Where the wave's enemies spawn from now on: up to 3 directions from the core (radians, WavePlan.sites); none = anywhere in the outer land no building sees. *nests* gives each site's nest slot (-1 = none): while that nest stands, its share spawns around it.
- `place_nest(slot: int, angle: float, hp: float, size: int, worth: float) -> void`: Puts nest *slot* (0 to NEST_SLOTS - 1) on the map with *hp*, *size* px across and *worth* rubble in its death drop: out of sight, near *angle* (a direction from the core). `structures_reported` says where it went.
- `place_front(slot: int, at: Vector2) -> void`: Opens front *slot* (one of the nest slots) at *at*: an unseen spot enemies enter the map round (FrontDirector picks it).
- `is_front(slot: int) -> bool`: Whether *slot* is a front rather than a nest or den.
- `place_den(index: int, angle: float, hp: float, size: int, worth: float) -> void`: Puts den *index* (0 to DEN_SLOTS - 1) on the map, asleep, like `place_nest()` (its structure slot is NEST_SLOTS + index).
- `set_den_state(index: int, hp: float, size: int, worth: float, awake: bool, empty: bool) -> void`: Changes den *index*'s look: awake (pouring out, its heart pulses), asleep, or *empty* (a dull shell). Its HP stays as it is.
- `set_den_horde(group: int, variants: Array[EnemyVariant], hp_scale: float, den_index: int) -> void`: Loads den horde group *group* (0 to DEN_GROUPS - 1) with up to DEN_GROUP_SIZE *variants* at *hp_scale*, spawning around den *den_index*.
- `queue_den_spawns(group: int, counts: Array[int]) -> void`: Spawns *counts* (one per variant of horde group *group*) around its den; plain Swarm pours out into the pixel horde.
- `static routes_to_horde(variant: EnemyVariant) -> bool`: Whether *variant* comes as pixel horde stacks rather than agents (phase E): a Swarm (1 px, plain or one of the four enemy elements) or a plain digger or flyer at its kind's size (a pixel in the horde); no affix, not a still test target.
- `release_den_boss(index: int, boss: EnemyVariant, hp_scale: float) -> void`: Spawns den *index*'s *boss* (at *hp_scale*) around it, in the den's own boss slot (DEN_BOSS_BASE + index): the den must still stand this tick.
- `agents_alive() -> int`: Living agents at the last stats readback (without the pixel horde: see `horde_alive`).
- `static structure_bytes(hp: float, size: int, worth: float, flags: int, color: Color) -> PackedByteArray`: An enemy building's variant record: a multipixel-kind body (ground turrets target it) that never moves, takes full damage of every type and never reaches the core; *flags* are VF_*.
- `spawn_custom(variant: EnemyVariant, hp_scale: float, count: int, mode: SpawnMode, at: Vector2) -> void`: Debug sandbox: spawns *count* of *variant* (at *hp_scale*) where *mode* says (*at* for SpawnMode.POINT). Custom spawns take the variant slots in turn, so enemies from recent spawns keep their own variant.
- `variant_in_slot(slot: int) -> EnemyVariant`: The enemy variant in variant table *slot* (as ProbeResult.Enemy.variant_slot names it), or null.
- `hp_scale_in_slot(slot: int) -> float`: The wave HP scale variant table *slot* was loaded with (1.0 if unknown).
- `kill_all() -> void`: Removes every enemy at once (no drops).
- `spawn_horde(at: Vector2, count: int, kind: int = HordeLayer.KIND_PLAIN) -> void`: Pixel horde: queues *count* enemies of horde *kind* (plain, or an element id) in a disk at world pixel *at* (the disk grows with the count, about half full). Needs pixel_horde.
- `set_horde_kind(kind: int, variant: EnemyVariant, hp_scale: float) -> void`: Pixel horde: horde kind *kind* (HordeLayer.KIND_PLAIN or an element id) takes *variant*'s HP, resists, worth, core damage and bite at *hp_scale*.
- `horde_kind_variant(kind: int) -> EnemyVariant`: What horde kind *kind* holds now (for hover texts), or null.
- `horde_kind_hp_scale(kind: int) -> float`: The wave HP scale horde kind *kind* was loaded with (1.0 if unknown).
- `debug_set_horde_status(area: Rect2i, status: int, seconds: float) -> void`: Debug (tests and playtests): the ground of *area* gets horde status *status* (StatusCatalog ids) for *seconds*; its other statuses and pushes there are cleared.
- `debug_horde_shock(at: Vector2i, radius: int, seconds: float = 0.25) -> void`: Debug (tests and playtests): a shockwave like a Charge's at world pixel *at*: the stacks within *radius* are pushed outward for *seconds*.
- `debug_horde_status(area: Rect2i) -> Dictionary[String, int]`: Debug (sync readback; tests and playtests only): pixels of *area* carrying each horde ground status (keys from StatusCatalog names, lower case) plus "pushed" and "shock".
- `horde_settings() -> HordeLayer.Settings`: The horde's knobs as this tick's passes take them.
- `debug_horde(area: Rect2i = Rect2i()) -> Dictionary[String, int]`: Debug (sync readback; tests and playtests only): horde stacks over *area*, or the whole map, in every layer: "stacks", "enemies", "biggest", and enemies per layer in "ground", "air" and "under" (hidden diggers).
- `save_map(path: String, meta: Dictionary) -> void`: Writes the world and its heights to *path* with *meta* (MapFile.meta); `map_saved` says when it is done.
- `load_world(world: PackedByteArray, heights: PackedByteArray, biome: PackedByteArray = PackedByteArray(), deco: PackedByteArray = PackedByteArray()) -> void`: Replaces the generated world with a saved one (MapFile.read) once generation has run. *biome* is the biome image (empty for a map saved before biomes: the classic palette), *deco* the floor decoration (empty for a map saved before it: bare floor).
- `set_turret(slot: int, at: Vector2, kind: int, ammo: float = 0.0, ore: float = 0.0, xp: float = 0.0, wear: float = 0.0) -> void`: Puts a built building of *kind* (a BuildingCatalog id) in GPU slot *slot* with *ammo* shots (a transmitter: rubble, plus *ore*), its XP and *wear* (damage taken), and clears the ground under it. Also used to move one: a turret's cooldown restarts. Utility buildings live in the same buffer: the turrets pass only draws them, and fog uses their sight.
- `set_turret_element(slot: int, element: int) -> void`: Makes the shots of the turret in GPU slot *slot* carry *element* (an ElementCatalog id; NONE = plain) from the next tick on, while it has element charges (see `add_element_shots()`); it stays through moves until the slot is cleared. A refinery's aura sets it (Buildings), and the debug panel.
- `turret_element(slot: int) -> int`: The element the turret in *slot* fires (ElementCatalog id).
- `add_element_shots(slot: int, shots: float) -> void`: Gives the turret in *slot* *shots* element charges on the next tick: each combat shot spends one, carrying its element (a refinery's aura; the debug panel gives plenty).
- `debug_set_status(agent: int, status: int, seconds: float) -> void`: Gives enemy *agent* (an agent index) *status* (a StatusCatalog id) for *seconds* from the next tick on (tests and debugging; turrets give statuses on the GPU).
- `add_ammo(slot: int, shots: float, ore: float = 0.0) -> void`: Adds *shots* to the turret in *slot* on the next tick (an ammo delivery), and *ore* to a transmitter's ore store. Negative amounts take from the stores (shipments).
- `add_repair(slot: int, hp: float) -> void`: Takes *hp* of wear off the building in *slot* on the next tick (a repair).
- `clear_turret(slot: int) -> void`: Empties GPU slot *slot*: the turrets pass skips it.
- `set_preview(at: Vector2, kind: int) -> void`: Shows what a turret of *kind* at *at* could hit: its range on each tier of ground, with spots hidden by hills darkened. A *kind* of -1 hides the preview.
- `set_light(direction: Vector3, color: Color, ambient: Color, glow: Color, night: float) -> void`: Sets the light the lighting pass uses: *direction* toward the light (x east, y south, z up), *color* with its strength in alpha, the *ambient* sky light and the buildings' *glow* (strength in alpha) and how far into the night it is (*night*, 0 by day to 1 at night).
- `regenerate(new_seed: int) -> void`
- `request_flow_read() -> void`: Asks for the distance field once: flow_read brings it a tick or two later (also while paused).
- `flow_size() -> int`
- `bins_per_side() -> int`
- `wave_boss_alive() -> bool`: Whether a wave's boss (a boss in the wave slots, not a den's) is alive at the last readback.

## Private methods

`_ready`, `_exit_tree`, `_process`, `_physics_process`, `_run_tick`, `_vent_deco`, `_debug_bytes`, `_horde_variant`, `_slot_goes_to_horde`, `_spawn_wave_horde`, `_structure_spawns`, `_spawn_round_structure`, `_place_structure`, `_place_at_sites`, `_open_fronts`, `_structure_agent`, `_stats_words`, `_rock_start`, `_heat_side`, `_structure_slots`, `_route_count`, `_set_alive`, `_sites_push`, `_variant_bytes`, `_no_spawns`, `_stage_record`, `_record_waits`, `_fold_adds`, `_record_runs`, `_queue_stroke`, `_take_paints`, `_regions_bytes`, `_init_gpu`, `_save_map`, `_gpu_frame`, `_canopy_push`, `_settle_flow`, `_dispatch_sim`, `_update_fog_textures`, `_on_masks_read`, `_on_flow_read`, `_on_probe_read`, `_on_visibility_read`, `_on_sight_read`, `_on_ammo_read`, `_finish_ammo_read`, `_on_stats_read`, `_set_boss_slots`, `_emit_tick_stats`, `_read_heat`, `_read_rock`, `_set_open`, `_on_nests_read`, `_on_horde_read`, `_apply_horde_read`, `_buildings_block`, `_report_gpu_time`, `_free_gpu`, `_make_shader`, `_make_texture`, `_image`, `_buffer`, `_zero_buffer`, `_joined`, `_make_set`, `_slot_groups`, `_dispatch`, `_split_list`, `_set_pass_ms`, `_push`

## class MarkOp

### Properties

- `cells: Rect2i`
- `on: bool`

### Methods

- `_init(rect: Rect2i, mark_on: bool) -> void`

## class TickAdds

### Properties

- `id: int`
- `ammo: Dictionary[int, Vector2]`
- `charges: Dictionary[int, float]`
- `repairs: Dictionary[int, float]`

## class RecordRun

### Properties

- `slot: int`
- `bytes: PackedByteArray`

## class PaintBatch

### Properties

- `centers: PackedInt32Array = PackedInt32Array()`
- `radius: int`
- `material: int`

### Methods

- `count() -> int`

## class PocketStamp

### Properties

- `mode: int`
- `at: Vector2`
- `radius: float`
- `deco: int`

### Methods

- `_init(new_mode: int, new_at: Vector2, new_radius: float, new_deco: int) -> void`

## class TickInput

### Properties

- `dt: float`
- `paints: Array[PaintBatch]`
- `mark_ops: Array[MarkOp]`
- `agents: int`
- `turrets: int`
- `reset_turrets: bool`
- `record_runs: Array[RecordRun]`
- `spawn_budget: PackedInt32Array`
- `variant_uploads: Dictionary[int, PackedByteArray]`
- `flow_view: bool`
- `read_flow: bool`
- `regenerate: bool`
- `preview: Vector4`
- `fog: bool`
- `sight: bool`
- `id: int`
- `ammo_adds: Dictionary[int, Vector2]`
- `repairs: Dictionary[int, float]`
- `occupancy_dirty: bool`
- `read_ammo: bool`
- `view_only: bool`
- `time: float`
- `spawn_mode: int`
- `spawn_at: Vector2`
- `kill_all: bool`
- `nest_place: int`
- `nest_angle: float`
- `structure_writes: Dictionary[int, PackedByteArray]`: Structure slot -> its agent record, written straight in (nests and dens in pockets).
- `cave_bytes: PackedByteArray`: The cave plan for the generator (empty = not the underground world).
- `region_bytes: PackedByteArray`: The surface plan for the generator (empty = not the surface world).
- `site_bytes: PackedByteArray`
- `routes: int`
- `route_seed: int`
- `probe: bool`
- `probe_at: Vector2`
- `probe_follow: int`
- `world_load: Array[PackedByteArray]`
- `height_load: PackedByteArray`
- `element_writes: Dictionary[int, int]`
- `element_adds: Dictionary[int, float]`
- `status_writes: Array[Vector3]`
- `bullets: bool`
- `clear_bullets: bool`
- `horde: bool`
- `horde_spawns: Array[HordeLayer.SpawnRing]`
- `horde_settings: HordeLayer.Settings`
- `horde_kinds: Dictionary[int, PackedByteArray]`
- `canopies: bool`
- `cursor: Vector3`
- `pockets: bool`
- `den_hints: Array[Vector3]`
- `pocket_stamps: Array[PocketStamp]`

## In scenes and resources

- `game/main.tscn` node `GpuWorld` (Node)
- `prototype/perf/perf_prototype.tscn` node `GpuWorld` (Node)

## Shaders

`prototype/perf/shaders/agents.glsl`, `prototype/perf/shaders/bullets.glsl`, `prototype/perf/shaders/canopy.glsl`, `prototype/perf/shaders/collect.glsl`, `prototype/perf/shaders/debris.glsl`, `prototype/perf/shaders/extract.glsl`, `prototype/perf/shaders/flow_cost.glsl`, `prototype/perf/shaders/flow_relax.glsl`, `prototype/perf/shaders/fog_sight.glsl`, `prototype/perf/shaders/light.glsl`, `prototype/perf/shaders/light_map.glsl`, `prototype/perf/shaders/mark.glsl`, `prototype/perf/shaders/masks.glsl`, `prototype/perf/shaders/occupancy.glsl`, `prototype/perf/shaders/paint.glsl`, `prototype/perf/shaders/pockets.glsl`, `prototype/perf/shaders/probe.glsl`, `prototype/perf/shaders/turret_init.glsl`, `prototype/perf/shaders/turrets.glsl`, `prototype/perf/shaders/world_generate.glsl`, `prototype/perf/shaders/world_render.glsl`, `prototype/perf/shaders/world_step.glsl`

## Uses

[BiomeCatalog](BiomeCatalog.md), [BuildingCatalog](BuildingCatalog.md), [CaveLayout](CaveLayout.md), [DecoCatalog](DecoCatalog.md), [ElementCatalog](ElementCatalog.md), [EnemyCatalog](EnemyCatalog.md), [EnemyVariant](EnemyVariant.md), [FrameCosts](FrameCosts.md), [HordeLayer](HordeLayer.md), [MapFile](MapFile.md), [PixelMaterial](PixelMaterial.md), [ProbeResult](ProbeResult.md), [StatusCatalog](StatusCatalog.md), [StructureSites](StructureSites.md), [SurfaceLayout](SurfaceLayout.md), [TerrainSettings](TerrainSettings.md), [VentSpot](VentSpot.md)

## Used by

[DenDirector](DenDirector.md), [FrontDirector](FrontDirector.md), [Main](Main.md), [perf_prototype](perf_prototype.md), [RoutesLayer](RoutesLayer.md), [ScaleBase](ScaleBase.md), [SpawnTools](SpawnTools.md)

## Tested by

[bench_bot_scenarios](bench_bot_scenarios.md), [bench_overlay_scenarios](bench_overlay_scenarios.md), [ScenarioTest](ScenarioTest.md), [test_boss_scenarios](test_boss_scenarios.md), [test_building_damage](test_building_damage.md), [test_cave_layout](test_cave_layout.md), [test_dens](test_dens.md), [test_fronts](test_fronts.md), [test_horde_scenarios](test_horde_scenarios.md), [test_overlays](test_overlays.md), [test_power_scenarios](test_power_scenarios.md), [test_sandbox_tools](test_sandbox_tools.md), [test_sappers_bosses](test_sappers_bosses.md), [test_turret_upload](test_turret_upload.md), [test_undiscovered_scenarios](test_undiscovered_scenarios.md), [test_waves](test_waves.md), [test_world_probe](test_world_probe.md)
