class_name GpuWorld
extends Node
## Owns the GPU pixel world: material sim, flow field, enemy agents and turrets, all in
## compute shaders on the main RenderingDevice. The result is exposed as [member texture].
##
## All RenderingDevice work runs on the render thread (RenderingServer.call_on_render_thread),
## so each tick's inputs are passed in as a [GpuWorld.TickInput] rather than shared variables.

## Emitted (on the main thread) with the GPU time of the last simulation tick, in ms.
signal gpu_time_measured(gpu_ms: float)
## Emitted (on the main thread) with one tick's counters, read back from the GPU a frame or
## two later: core damage dealt, agents killed, rubble collected, agents alive.
signal tick_stats(core_damage: int, kills: int, rubble: int, alive: int, ore: int, acid_ate: int)
## Emitted (on the main thread) with a copy of the fog picture each time a new one is swapped
## in: one 32-bit value per world pixel, bit 0 = ground visible, bit 1 = air visible. Empty
## when fog of war is off.
signal visibility_read(data: PackedByteArray)
## About once a second (MASKS_READ_TICKS), with or without fog: the world masks, one byte per
## pixel of bits worked out on the GPU (shaders/masks.glsl; see WorldMasks). Placement checks
## them for rock, so buildings may go into fog but not into stone (user, 2026-12-15), with one
## byte per spot instead of a building's 25 pixels.
signal masks_read(data: PackedByteArray)
## After request_flow_read(): the ground enemies' distance-to-core field (the true route, not the
## alternates), one float per flow cell (flow_size()² of them, row by row; INF_DIST where no path
## leads). Read without stalling, a tick or two after the request.
signal flow_read(dist: PackedFloat32Array)
const MASKS_READ_TICKS: int = 60
## The real fog picture, also while fog_of_war is off (then visibility_read says "all visible"
## but the bot still needs to see where rock stops sight to find the tunnel mouths). Only
## computed with fog off while something listens.
signal sight_read(data: PackedByteArray)
## Where enemies took damage in the last tick: cell center (world px) -> HP of damage, summed
## per HEAT_CELL cell (only cells that saw any). The activity map's heat.
signal enemies_hit(heat: Dictionary[Vector2, float])
## Every DROPS_EVERY ticks: units of loose rubble and ore bits lying outside the core's pickup,
## cell center -> units, per HEAT_CELL cell (only cells holding any). The bot's drops map.
signal drops_seen(drops: Dictionary[Vector2, float])
## Rock the player's turrets and blasts broke since the last report (about four
## times a second): cell center -> pixels weighted by hardness (ROCK_NOISE_* in common.glslinc),
## per HEAT_CELL cell (only cells that saw any). Main turns it into noise.
signal rock_broken(cells: Dictionary[Vector2, float])
## Emitted (on the main thread) every few ticks with each slot's stores (x = ammo, or a
## transmitter's rubble; y = a transmitter's ore; z = a turret's XP; w = the building's wear,
## damage taken from enemies), including deliveries and repairs the GPU hadn't seen yet when
## it was read (so the CPU doesn't send them twice).
signal ammo_read(levels: PackedVector4Array)
## Emitted (on the main thread) with the ammo read: for each slot, the seconds it stays dark
## after an electric enemy's EMP (0 = working).
signal dark_read(seconds: PackedFloat32Array)
## Emitted (on the main thread) with the ammo read: each slot's element charges (a refinery's
## aura; see [method add_element_shots]), including charges sent that the GPU hadn't seen yet.
signal element_shots_read(shots: PackedFloat32Array)
## A map file was written by [method save_map] ([param ok] false if it failed).
signal map_saved(path: String, ok: bool)
## Enemy buildings changed on the GPU this tick: [param destroyed] has a bit per structure slot
## killed (nests 0-7, dens 8-23), and [param placed] maps each newly placed slot to where it went.
signal structures_reported(destroyed: int, placed: Dictionary[int, Vector2])
## Enemy buildings took damage this tick: [param hit] has a bit per structure slot (as above).
signal structures_hit(hit: int)
## Which enemy buildings have a path to the core changed: [param open] has a bit per structure
## slot (as above). One sealed in its pocket stays dormant (user, 2026-12-17).
signal structures_open(open: int)
## Transmitters (or the core) picked up [param units] of essence shards this tick.
signal essence_collected(units: int)
## A boss in variant table [param slot] (variant_in_slot) ended: it died, or it reached the core
## ([param reached_core]) with [param hp_left] HP.
signal boss_ended(slot: int, reached_core: bool, hp_left: float)
## Every tick while [member probing]: what lies under [member probe_at] (the world cell, the
## nearest visible enemy) and how the enemy [member probe_follow] is doing.
signal probe_read(result: ProbeResult)
## The pixel horde's counters of one tick (pixel_horde on): enemies alive, enemies that reached
## the core, enemies spawned, enemies killed.
signal horde_read(alive: int, core_hits: int, spawned: int, killed: int)

## Where queued spawns appear (agents.glsl spawn_mode): the wave's sites (out in the land
## beyond the cocoon, on ground no building sees; see set_spawn_sites), the map edges, or
## around [member spawn_at].
enum SpawnMode { SITES, EDGES, POINT }

const SHADER_GENERATE: RDShaderFile = preload("res://prototype/perf/shaders/world_generate.glsl")
const SHADER_STEP: RDShaderFile = preload("res://prototype/perf/shaders/world_step.glsl")
const SHADER_RENDER: RDShaderFile = preload("res://prototype/perf/shaders/world_render.glsl")
const SHADER_COST: RDShaderFile = preload("res://prototype/perf/shaders/flow_cost.glsl")
const SHADER_RELAX: RDShaderFile = preload("res://prototype/perf/shaders/flow_relax.glsl")
const SHADER_AGENTS: RDShaderFile = preload("res://prototype/perf/shaders/agents.glsl")
const SHADER_PAINT: RDShaderFile = preload("res://prototype/perf/shaders/paint.glsl")
const SHADER_MARK: RDShaderFile = preload("res://prototype/perf/shaders/mark.glsl")
const SHADER_TURRET_INIT: RDShaderFile = preload("res://prototype/perf/shaders/turret_init.glsl")
const SHADER_TURRETS: RDShaderFile = preload("res://prototype/perf/shaders/turrets.glsl")
const SHADER_COLLECT: RDShaderFile = preload("res://prototype/perf/shaders/collect.glsl")
const SHADER_EXTRACT: RDShaderFile = preload("res://prototype/perf/shaders/extract.glsl")
const SHADER_FOG: RDShaderFile = preload("res://prototype/perf/shaders/fog_sight.glsl")
const SHADER_DEBRIS: RDShaderFile = preload("res://prototype/perf/shaders/debris.glsl")
const SHADER_OCCUPANCY: RDShaderFile = preload("res://prototype/perf/shaders/occupancy.glsl")
const SHADER_MASKS: RDShaderFile = preload("res://prototype/perf/shaders/masks.glsl")
const SHADER_LIGHT: RDShaderFile = preload("res://prototype/perf/shaders/light.glsl")
const SHADER_LIGHT_MAP: RDShaderFile = preload("res://prototype/perf/shaders/light_map.glsl")
const SHADER_PROBE: RDShaderFile = preload("res://prototype/perf/shaders/probe.glsl")
const SHADER_BULLETS: RDShaderFile = preload("res://prototype/perf/shaders/bullets.glsl")
const SHADER_CANOPY: RDShaderFile = preload("res://prototype/perf/shaders/canopy.glsl")
# canopy.glsl modes and its reveal grid's cell size (REVEAL_CELL there).
const CANOPY_BUILD: int = 0
const CANOPY_REVEAL: int = 1
const CANOPY_DRAW: int = 2
const CANOPY_REVEAL_CELL: int = 4
const SHADER_POCKETS: RDShaderFile = preload("res://prototype/perf/shaders/pockets.glsl")
# pockets.glsl modes; hazard pockets burst-check every POCKET_TICKS ticks.
const POCKETS_BURST: int = 0
const POCKETS_DEN: int = 1
const POCKETS_STAMP: int = 2
const POCKETS_TAP: int = 3
const POCKETS_RELEASE: int = 4
const POCKET_TICKS: int = 2
## A vent is 5 px across. Mirrors VENT_RADIUS in deco.glslinc.
const VENT_RADIUS: float = 2.5
## How far round a vent an extractor drains its sealed pocket, in px (the generator's floor pockets
## reach 7), and how far the gas of a wrecked one reaches at first.
const VENT_TAP_RADIUS: float = 9.0
const VENT_BURST_RADIUS: float = 6.0
## How far the cracks round a sleeping den reach, in px (pockets.glsl MODE_DEN).
const DEN_HINT_RADIUS: float = 22.0
## World pixels per light map cell (CELL in light_map.glsl).
const LIGHT_MAP_CELL: int = 4

const AGENT_BYTES: int = 32
## Enemy status words per agent (AGENT_STATUS_WORDS in common.glslinc): a tick count per
## StatusCatalog status, then this tick's push (x, y).
const AGENT_STATUS_WORDS: int = 8
const TURRET_BYTES: int = 96
## Bytes the turrets pass reports per slot: vec4(ammo, ore, xp, wear), element charges, seconds
## left dark (Report in turrets.glsl; each part is its own block).
const REPORT_BYTES: int = 24
## Byte offsets in a turret record (see turret_common.glslinc): the two stores (ammo, ore)
## side by side, then their pending deliveries side by side.
const MODE_OFFSET: int = 20
const STORES_OFFSET: int = 32
const ADDS_OFFSET: int = 40
const MAGAZINE_OFFSET: int = 48
## A building's wear (damage taken) and the wear that wrecks it.
const WEAR_OFFSET: int = 52
const MAX_HP_OFFSET: int = 56
## A turret's XP (damage dealt). After it (64-79): the Drill's held target and ramp, the
## element its shots carry, its element charges, the charges delivered this tick and the end of
## the Drill's beam (then padding to 96); set_turret leaves target, ramp and beam zero.
const XP_OFFSET: int = 60
const ELEMENT_OFFSET: int = 72
const ELEMENT_SHOTS_OFFSET: int = 76
const ELEMENT_ADD_OFFSET: int = 80
## Entries in the mortar blast ring (BLAST_SLOTS in common.glslinc).
const BLAST_SLOTS: int = 128
## Bosses' own target list after the bin counts: a count plus this many agent indexes
## (BOSS_SLOTS in common.glslinc).
const BOSS_SLOTS: int = 16
## Flying debris particles in the ring (DEBRIS_SLOTS in common.glslinc), 32 bytes each.
const DEBRIS_SLOTS: int = 16384
## Bullets in flight at most (a ring: past this the oldest are overwritten). Kept in step with
## BULLET_SLOTS and the Bullet record in common.glslinc.
const BULLET_SLOTS: int = 65536
const BULLET_BYTES: int = 32
## The enemy variant table's spawnable slots (VARIANT_SLOTS in common.glslinc): two waves'
## worth (WAVE_SLOTS), then the dens' hordes, DEN_GROUPS groups of DEN_GROUP_SIZE variants,
## then one boss slot per den (DEN_BOSS_BASE + den index), then WAVE_BOSS_SLOTS slots the waves'
## bosses take in turn (WAVE_BOSS_BASE: a slow boss outlives its wave's half of the table).
const VARIANT_SLOTS: int = 52
const WAVE_SLOTS: int = 20
const DEN_GROUPS: int = 4
const DEN_GROUP_SIZE: int = 3
const DEN_BOSS_BASE: int = WAVE_SLOTS + DEN_GROUPS * DEN_GROUP_SIZE
const VARIANTS_PER_WAVE: int = 10
const WAVE_BOSS_BASE: int = DEN_BOSS_BASE + DEN_SLOTS
const WAVE_BOSS_SLOTS: int = 4
## Bytes before the first variant record: the spawn count per slot (a multiple of 16).
const VARIANT_HEADER: int = VARIANT_SLOTS * 4
const VARIANT_BYTES: int = 64
## Enemy buildings (STRUCTURE_SLOTS in common.glslinc): the first agents are reserved for them,
## nests in 0 to NEST_SLOTS - 1 and dens after; structure i's record sits after the spawnable
## slots, at VARIANT_SLOTS + i.
const STRUCTURE_SLOTS: int = 24
const NEST_SLOTS: int = 8
const DEN_SLOTS: int = STRUCTURE_SLOTS - NEST_SLOTS
## Most shapes in the underground world's plan (CaveLayout) the generator carves.
const MAX_CAVE_SHAPES: int = 4096
## Most nest and den clearings in the surface world's plan (SurfaceLayout), and the smallest
## region size the regions buffer is made for (TerrainSettings.region_size's lower end).
const MAX_SURFACE_SITES: int = 64
const MIN_REGION_SIZE: float = 48.0
## Den flags in a structure record (VF_DEN, VF_AWAKE, VF_EMPTY in common.glslinc).
const VF_DEN: int = 8
const VF_AWAKE: int = 16
## An empty den: drawn as a shell, never targeted.
const VF_EMPTY: int = 32
## The nest flag in a variant record (VF_NEST in common.glslinc).
const VF_NEST: int = 4
## A front (see place_front): a nest that is "empty", so it is never drawn (is_front in
## common.glslinc).
const VF_FRONT: int = VF_NEST | VF_EMPTY
## How enemy buildings look: their body color (variant record).
const NEST_COLOR: Color = Color(0.55, 0.22, 0.5)
const DEN_COLOR: Color = Color(0.42, 0.3, 0.22)
const DEN_EMPTY_COLOR: Color = Color(0.3, 0.28, 0.27)
## How wide the ring round a nest or den is that its horde enemies pour out into (NEST_RING in
## agents.glsl), in px.
const HORDE_NEST_RING: float = 5.0
## Sim ticks between ammo readbacks.
const AMMO_READ_TICKS: int = 6
## Most sim ticks one physics frame may run (3x game speed needs 3).
const MAX_TICKS_PER_FRAME: int = 4
## Most workgroups one dispatch may have along an axis that every Vulkan device supports.
const MAX_GROUPS: int = 65535
## Groups per row for passes that run one workgroup per building slot (see _slot_groups).
const SLOT_GROUP_ROW: int = 4096
## Most brush strokes one tick paints (ivec2 centers on the GPU); the rest wait for the next tick.
## Every placed building clears its ground with one, so it matches the largest base.
const MAX_PAINTS: int = 131072
## Turret kind value that marks an empty slot (matches T_NONE in turret_common.glslinc).
const TURRET_NONE: int = 255
const INF_DIST: float = 1.0e9
const TIMESTAMP_START: String = "pixel_world_start"
const TIMESTAMP_END: String = "pixel_world_end"
# With time_passes: where the turret pass, the bullets pass and the lighting start.
const TIMESTAMP_TURRETS: String = "pixel_world_turrets"
const TIMESTAMP_BULLETS: String = "pixel_world_bullets"
const TIMESTAMP_LIGHT: String = "pixel_world_light"
const TIMESTAMP_LIGHT_END: String = "pixel_world_light_end"
const TIMESTAMP_CANOPY: String = "pixel_world_canopy"
const TIMESTAMP_HORDE: String = "pixel_world_horde"
const TIMESTAMP_HORDE_END: String = "pixel_world_horde_end"
## Per-tick counters (see Stats in agents.glsl): 7 plain ones, nests destroyed and placed, a
## position per nest slot, structures hit, structures open (STAT_STRUCTURES_* in
## common.glslinc), essence picked up (STAT_ESSENCE), the living bosses' slots (STAT_BOSS_ALIVE)
## and the bosses that ended this tick (STAT_BOSS_ENDS).
const STATS_COUNT: int = 15 + STRUCTURE_SLOTS * 2 + STAT_BOSS_END_MAX * 2
const STAT_STRUCTURES_HIT: int = 9 + STRUCTURE_SLOTS * 2
const STAT_STRUCTURES_OPEN: int = 10 + STRUCTURE_SLOTS * 2
const STAT_ESSENCE: int = 11 + STRUCTURE_SLOTS * 2
const STAT_BOSS_ALIVE: int = 12 + STRUCTURE_SLOTS * 2
const STAT_BOSS_ENDS: int = 14 + STRUCTURE_SLOTS * 2
const STAT_BOSS_END_MAX: int = 4
## Set in the open word when the sim wrote it (not on paused frames).
const STAT_OPEN_WRITTEN: int = 1 << 31
## Activity heat cells (px, each side) after the counters: damage enemies took there this tick
## (HEAT_CELL in common.glslinc). Read back with the stats as enemies_hit.
const HEAT_CELL: int = 16
## Ticks between rock_broken reports (the rock cells add up on the GPU in between).
const ROCK_READ_TICKS: int = 15
## Preview modes (match preview_mode in world_render.glsl).
const PREVIEW_NONE: int = 0
const PREVIEW_SIGHT: int = 1
const PREVIEW_LOBBED: int = 2
const PREVIEW_FLAT: int = 3
## Largest turret sight radius any setup uses (T_SIGHT in turret_common.glslinc); sizes the
## rays per viewer in the fog pass.
const MAX_TURRET_SIGHT: float = 110.0
## Fog visibility bits: ground and air visible.
const VIS_ALL: int = 3

@export var world_size: int = 1024
## World pixels per flow-field cell (each side).
@export var cell_px: int = 4
## Agent buffer capacity; the active count can change up to this without reallocating.
@export var max_agents: int = 1048576
## Flow-field relaxation steps per frame (even, so the result ends in buffer A).
@export var relax_iterations: int = 16
## Alternate routes (user, 2026-12-15): with this many enemies alive, ROUTE_FIELDS more fields
## to the core are relaxed from the same cost map warped by seeded noise (a new seed each wave),
## and ground enemies split between them and the true field, so big waves take several routes.
## They switch off again below 70% of it. 0 = never.
@export var routes_from_alive: int = 300
## How strongly the noise bends the alternate routes (a cell costs up to 1 + this times more).
@export_range(0.0, 4.0, 0.1) var route_warp: float = 1.5
@export var world_seed: int = 1
## Building slots the GPU holds (turrets and every other building share them): the cap on
## buildings in a run (Buildings refuses past it). 131072 leaves room for the 100k-turret goal
## (2026-12-23); each slot costs about 112 bytes of GPU memory.
@export var max_turrets: int = 131072
## Spatial grid bin size in world pixels (each side), for turret targeting.
@export var bin_px: int = 16
## Agents stored per bin; extra agents in a crowded bin are skipped for targeting that tick.
@export var bin_cap: int = 16

@export_group("World layout")
## World pixels per noise feature (bigger = larger rock and pond patches).
@export var noise_scale: float = 64.0
@export var core_radius: float = 10.0
## Terrain is cleared within this distance of the core at generation.
@export var clear_radius: float = 48.0
## Rubble within this distance of the core is collected automatically (outlined on the map).
## 0 = none (perf test).
@export var collect_radius: float = 0.0
## Chance per tick that one rubble pixel inside the collect radius is collected.
@export var collect_rate: float = 0.02
## Debris efficiency: share of a kill's rubble that drops (the game sets it from its upgrade).
@export var salvage_scale: float = 1.0
## Multiplies each enemy kind's chance to drop one ore when killed (EnemyCatalog.ORE_DROP).
@export var ore_drop_scale: float = 1.0
## Units of loose debris (rubble, and separately ore bits) each transmitter siphons per second
## from the piles in its reach; a pile shrinks a few units at a time.
@export var siphon_rate: float = 10.0
## Multiplies every building's and the core's sight (Sight range upgrade).
var sight_scale: float = 1.0
## Levels added to every viewer's eye height (Mast height upgrade).
var eye_bonus: float = 0.0
## Upgrade multipliers for every transmitter: store size (Store size) and siphon pace
## (Pickup speed).
var store_scale: float = 1.0
var pickup_speed_scale: float = 1.0
## Combat upgrade multipliers per turret kind (gun, rail, mortar, pulse, flame): damage (the
## mortar: blast radius), fire rate and range.
var turret_damage_scale: Array[float] = [1.0, 1.0, 1.0, 1.0, 1.0]
## Magazine size upgrade: every turret holds this many times its magazine (BuildingCatalog).
var magazine_scale: float = 1.0
var turret_rate_scale: Array[float] = [1.0, 1.0, 1.0, 1.0, 1.0]
var turret_range_scale: Array[float] = [1.0, 1.0, 1.0, 1.0, 1.0]
## Height map generator settings (hills, cliffs, canyons, water).
@export var terrain: TerrainSettings = TerrainSettings.new()
## Levels an explosion digs per sim pass (limited by [member TerrainSettings.dig_limit]).
@export var dig_rate: float = 0.15
## Draw a contour line at every tier of height (a debug view, off by default: the lit terrain
## shows height on its own; DESIGN.md "Terrain depth").
@export var show_contours: bool = false
## The core's color (the player picks it in Settings: Preferences.core_color); its night glow is a
## paler shade of it.
@export var core_color: Color = Color(0.3, 0.9, 1.0)
## Guns and railguns can't shoot through hills. Off = they see through them (for perf tests).
@export var line_of_sight: bool = true

@export_group("Fog of war")
## Off = the whole map is visible.
@export var fog_of_war: bool = true
## On = ground never seen is black until explored. Off (default) = the map is known: ground out
## of sight shows dim (as last seen, or as it is if never seen) and only sight shows enemies.
## In the game, change it through Main.set_undiscovered_black, so the UI keeps quiet about it too.
@export var hide_unexplored: bool = false
## How far the core sees, in world pixels.
@export var core_sight: float = 40.0
## Height of the core's eye above the ground, in levels (turrets use EYE_HEIGHT, 1 level).
@export var core_eye: float = 3.0
## Sim ticks per full visibility update: each tick handles 1/fog_rounds of the viewers, and
## the finished picture is swapped in after the last turn. Enemies are checked against the
## picture every tick, so a slow update only delays changes to it (a new turret, a crater).
## Measured with 8,000 turrets: 6 ticks ~1.5 ms per tick, 12 ~0.7 ms, 30 ~0.3 ms.
@export_range(1, 120) var fog_rounds: int = 30

@export_group("Agents and turrets")
@export var agent_speed_scale: float = 1.0
## Perf-test mode: every dead agent respawns immediately. Off = agents spawn only through
## [method queue_spawns].
@export var auto_respawn: bool = true
## Perf-test mode: [member turret_count] turrets on a spiral. Off = turrets from [method set_turret].
@export var use_turret_spiral: bool = true
## Perf spiral: every turret this kind (0 Riveter, 1 Drill, 2 Charge, 3 Emitter); -1 mixes them.
@export_range(-1, 3) var spiral_kind: int = -1:
	set(value):
		spiral_kind = value
		_turrets_dirty = true
## Perf: time some passes on their own (pass_ms). Splits the tick's compute list at each, which
## costs a little itself.
@export var time_passes: bool = false
## With time_passes: GPU ms of the horde, turrets, bullets, canopy and light (light map + light)
## passes, averaged over about a second.
var pass_ms: Dictionary[String, float] = {}
## Prototype (2026-12-21): guns fire flying bullets (bullets.glsl) instead of hitting at once.
@export var bullets: bool = false:
	set(value):
		if bullets and not value:
			_clear_bullets = true # Bullets in flight would otherwise hang in the air.
		bullets = value
## Multiplies fire and acid damage to buildings; set from each wave's HP scale (set_variants).
@export var hazard_scale: float = 1.0

@export_group("Pixel horde")
## The pixel horde (docs/pixel_horde_plan.md): enemies as per-pixel stacks flowing to the core.
## Its passes only run while stacks are alive, so an empty horde costs nothing.
@export var pixel_horde: bool = false
## Most enemies one pixel holds (plain kind).
@export_range(1, 255) var horde_max_stack: int = 255
## Chance per tick a full stack moves (a lone enemy 60% of this).
@export_range(0.0, 1.0) var horde_move_chance: float = 0.6
## Share of a stack that goes when it moves (at least one enemy).
@export_range(0.01, 1.0) var horde_move_share: float = 0.25
## Pull toward emptier pixels: pixels of path per full stack of difference.
@export var horde_crowd: float = 2.0
## Random wander added to each move choice, in pixels of path: 0 = marching lines.
@export var horde_jitter: float = 0.6
## How the dense part of the horde looks (user, 2026-12-21: wants to see both): smooth
## brightness by count, or textured bodies jostling. Debug panel: "Horde look".
@export var horde_look: HordeLayer.Look = HordeLayer.Look.SMOOTH
## Enemies in horde stacks, from the last readback.
var horde_alive: int = 0
## Variant table slots holding a living boss at the last readback (a bit per slot).
var boss_slots: int = 0
## Running totals since the map was made: horde enemies spawned, that reached the core and
## killed (spawned = alive + core + killed).
var horde_spawned_total: int = 0
var horde_core_total: int = 0
var horde_killed_total: int = 0

@export_group("Lighting")
## Light the world with the sun or moon (light.glsl): raised rock, shadows, normals, shine.
## Off = the flat look with simple hill shading.
@export var lighting: bool = false
## Terrain height levels to world pixels of height when lighting (more = steeper-looking hills).
@export var light_relief: float = 1.0
## How tall stone and ore stand above the ground, in world pixels.
@export var rock_height: float = 4.0
## How dark shadows are: 0 none, 1 only sky light left.
@export_range(0.0, 1.0) var shadow_strength: float = 0.8
## How much nearby taller surfaces darken the ground.
@export_range(0.0, 1.0) var occlusion_strength: float = 0.5
## Terrain depth (user, 2026-12-23; DESIGN.md "Terrain depth"): the lit land's wide slope
## shading, valleys, hill shadows and terraces. Off = the lighting from before (for comparing
## looks and measuring the cost).
@export var terrain_depth: bool = true
## How many times steeper the land's slopes look in the light
## than they are, measured a few px wide, so gentle hills and ramps read (1 = true slope only).
@export_range(0.0, 20.0) var terrain_shading: float = 5.0
## How much less sky light valleys get (ground below the land about 12 px around it).
@export_range(0.0, 1.0) var valley_shade: float = 0.35
## How far hills and cliffs cast their shadows, in world pixels (0 = only short near shadows).
@export_range(0.0, 72.0) var hill_shadow_reach: float = 48.0
## How brightly fire, acid, blasts and beams light their surroundings at night.
@export var fire_light: float = 7.0
## Share of that light by day.
@export_range(0.0, 1.0) var fire_light_by_day: float = 0.25
## Toward the light (x east, y south, z up); set by a day cycle through [method set_light].
var light_direction: Vector3 = Vector3(-0.3, -0.5, 0.8)
## The light's color; alpha is its strength.
var light_color: Color = Color(1.0, 0.96, 0.86, 0.75)
var ambient_light: Color = Color(0.42, 0.42, 0.48)
## Buildings' own glow (rgb; alpha = strength, 0 by day): lights their bodies and the ground
## around them.
var building_glow: Color = Color(1.0, 0.78, 0.5, 0.0)
## 0 by day, 1 at night (set_light): scales fire light between fire_light_by_day and full.
var night_share: float = 0.0

@export_group("Air layer")
## Tree crowns over the world (canopy.glsl; surface world phase 4): drawn over enemies, see-through
## round enemies, buildings and the cursor. Looks only.
@export var canopies: bool = true
## How far round the cursor crowns clear, in world px (0 = they don't).
@export var canopy_cursor_radius: float = 14.0
## How much sunlight drifting cloud shadows take away (0 = none). Needs lighting.
@export_range(0.0, 1.0) var cloud_shadows: float = 0.3

## Displays the world colors; assign to a Sprite2D or TextureRect.
var texture: Texture2DRD = Texture2DRD.new()
## The terrain as last seen: alpha 1 where the ground was ever in sight, 0 where it never was.
var memory_texture: Texture2DRD = Texture2DRD.new()
var agent_count: int = 10000:
	set(value):
		agent_count = clampi(value, 0, max_agents)
var turret_count: int = 0:
	set(value):
		turret_count = clampi(value, 0, max_turrets)
		_turrets_dirty = true
var show_flow: bool = false
## While paused the world stops simulating and drawing (e.g. after the core is destroyed).
var paused: bool = false
## While frozen (the player paused the game) the sim stops but the world is still drawn, so
## new buildings, moves and placement previews show.
var frozen: bool = false
# Game time not yet simulated. Engine.time_scale scales the physics delta, so at 2x speed two
# fixed sim ticks run per physics frame and at 0.5x one runs every other frame.
var _sim_time: float = 0.0

# Placement preview drawn by the render pass: x, y = turret position, z = base range,
# w = PREVIEW_* mode.
var _preview: Vector4 = Vector4.ZERO
## Transmitters' link range (set by the game): the radius shown when placing one and the
## circle each picks up piles in (extract.glsl).
var link_range: float = 24.0

var _turrets_dirty: bool = false
# Player turret records as last written here (TURRET_BYTES each), and per slot whether the record
# waits for upload (1). Only changed slots are uploaded, so the others keep what the GPU did with
# theirs (cooldowns, ammo). One long array, so neighbors go up in one copy (2026-12-28).
var _records: PackedByteArray = PackedByteArray()
var _record_changed: PackedByteArray = PackedByteArray()
var _records_waiting: bool = false
var _placed_turrets: int = 0
# Deliveries waiting for the next tick's upload: slot -> (ammo, ore).
var _ammo_adds: Dictionary[int, Vector2] = {}
# Repairs waiting for the next tick's upload: slot -> HP of wear taken off.
var _repairs: Dictionary[int, float] = {}
# The element each turret slot's shots carry (ElementCatalog ids; missing = plain). Kept on
# the CPU so a moved turret keeps it.
var _turret_elements: Dictionary[int, int] = {}
# Element changes waiting for the next tick's upload: slot -> element.
var _element_writes: Dictionary[int, int] = {}
# Element charges waiting for the next tick's upload: slot -> charges.
var _element_adds: Dictionary[int, float] = {}
# Status timers to set on the next tick (tests, debug): Vector3(agent, status, seconds).
var _status_writes: Array[Vector3] = []
# Buildings were placed, moved or removed: the occupancy image is restamped on the next tick.
var _occupancy_dirty: bool = false
var _clear_bullets: bool = false
# Uploaded deliveries and repairs the last readback may not include yet, one entry a tick.
var _pending_adds: Array[TickAdds] = []
var _tick_id: int = 0
# CPU-side dice (which nest gets a spawn's remainder), seeded from the map on each new map so a
# run on the same seed rolls the same (scenario tests, 2026-12-21).
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
# Agents waiting to spawn, per EnemyCatalog kind.
# Spawns asked for since the last tick, per variant table slot.
var _pending_spawns: PackedInt32Array = _no_spawns()
# The table half the current wave's variants live in (see set_variants).
var _variant_base: int = 0
# The current wave's variant slots, by its plan's index (its boss in a wave boss slot), and the
# wave boss slot the next boss takes.
var _wave_slots: PackedInt32Array = PackedInt32Array()
var _next_wave_boss: int = 0
# Variant table slots to upload on the next tick.
var _variant_uploads: Dictionary[int, PackedByteArray] = {}
# What each spawnable slot holds, for the enemy card: slot -> [EnemyVariant, hp_scale].
var _slot_variants: Dictionary[int, Array] = {}
## The world probe (shaders/probe.glsl): while [member probing], each tick looks at
## [member probe_at] (world px) and reports through [signal probe_read].
var probing: bool = false
var probe_at: Vector2 = Vector2.ZERO
## An enemy (agent index) the probe reports on each tick wherever it is, or -1.
var probe_follow: int = -1
## How far past an enemy's body edge the cursor may be and still hover it, in world px.
var probe_reach: float = 2.5
var _probe_buf: RID
## The cave plan the generator carves (MAX_CAVE_SHAPES CaveLayout shapes).
var _cave_buf: RID
## The surface plan (SurfaceLayout): region seeds and clearings; the biome table
## (BiomeCatalog); each pixel's biome id (r8ui, BiomeCatalog.CLASSIC off the surface world).
var _regions_buf: RID
var _sites_buf: RID
var _biome_table_buf: RID
var _biome_tex: RID
## Each pixel's floor decoration (r8ui, deco.glslinc / DecoCatalog: kind + variant; none off the
## surface world but scorch marks).
var _deco_tex: RID
## Tree crowns (canopy.glsl, r32ui: offset to the trunk pixel, dome, tone; 0 = none), rebuilt
## from the trunks on a new map, a loaded map and after painting; and the reveal grid
## (r8ui, CANOPY_REVEAL_CELL px cells holding an enemy or a building), rebuilt each tick.
var _canopy_tex: RID
var _reveal_tex: RID
var _p_canopy: RID
var _set_canopy: RID
## Hidden things (surface phase 5): hazard pockets burst, den cracks (pockets.glsl).
var _p_pockets: RID
var _set_pockets: RID
## Den slots whose cracks glow (asleep); a den waking puts its glow out.
var _den_hints: Dictionary[int, Vector2] = {}
## Den crack stamps waiting for the next tick: x, y in world px, z = 1 asleep / 0 awake.
var _den_hint_ops: Array[Vector3] = []
## Pockets and vents to stamp, tap or burst on the next tick, in order.
var _pocket_stamps: Array[PocketStamp] = []
var _p_probe: RID
var _set_probe: RID
# The enemy variant table: spawn counts per slot (VARIANT_HEADER), then VARIANT_SLOTS
# records of VARIANT_BYTES (see Variant in common.glslinc).
var _variants_buf: RID
var _paint_queue: Array[PaintBatch] = []
# Mark tool rectangles waiting for the next frame (see mark).
var _mark_queue: Array[MarkOp] = []
var _regenerate_requested: bool = true
# Debug sandbox: where queued spawns appear, the next variant slot custom spawns use, a
# pending kill-all and a saved map waiting to be uploaded (world, height) after generation.
var spawn_mode: SpawnMode = SpawnMode.SITES
var spawn_at: Vector2 = Vector2.ZERO
## The current wave's spawn sites: up to 3 directions from the core in radians (WavePlan.sites).
var spawn_sites: PackedFloat32Array = PackedFloat32Array()
var _sandbox_slot: int = 0
## Nests: the slots waiting to be placed (slot -> direction from the core in radians; the GPU
## places one per tick on unseen ground near that direction until one fits).
var _nest_requests: Dictionary[int, float] = {}
# Fronts waiting to be opened: slot -> position.
var _front_places: Dictionary[int, Vector2] = {}
## Each requested structure's record (its max HP for placing it in a pocket).
var _structure_records: Dictionary[int, PackedByteArray] = {}
## The underground world's plan when terrain.caves (null otherwise): made with the map, it
## holds the pockets nests and dens go into.
var cave_layout: CaveLayout = null
## The surface world's plan when terrain.surface_biomes (null otherwise): biome regions and
## the clearings nests and dens go into.
var surface_layout: SurfaceLayout = null
## Structures with a path to the core at the last report (bits per slot, see structures_open).
var open_structures: int = 0
## The current wave's sites' nests (slot + 1 per byte, see agents.glsl site_nests).
var _site_nests: int = 0
## Sim ticks since the map was made: nests wait NEST_SETTLE_TICKS for the flow field to reach
## the outer land (until then no spot there has a path and they would land far off course).
var _ticks_since_map: int = 0
const NEST_SETTLE_TICKS: int = 120
## Relax passes per flow cell of the map's width on a new map (even; a pass carries the field one
## cell on, and routes wind).
const SETTLE_FLOW_PASSES: int = 2
var _kill_all_requested: bool = false
var _horde: HordeLayer = null # Render thread (made in _init_gpu when pixel_horde is on).
# The horde's shared buffers the turrets and bullets passes bind: _horde's, or tiny stand-ins
# while the horde is off.
var _horde_buffers: HordeLayer = null
var _horde_kind_uploads: Dictionary[int, PackedByteArray] = {}
var _horde_spawns: Array[HordeLayer.SpawnRing] = []
# Den horde groups' dens (group -> den index), for routing their swarm into the horde.
var _den_of_group: Dictionary[int, int] = {}
# What each horde kind holds, for the hover text: kind -> [EnemyVariant, hp_scale].
var _horde_kind_variants: Dictionary[int, Array] = {}
var _horde_grace: int = 0 # Ticks the horde passes run on after a spawn whatever alive says.
var _flow_read_requested: bool = false
## Nests' and dens' positions by structure slot, as the GPU placed them.
var structure_positions: Dictionary[int, Vector2] = {}
var _world_load: Array[PackedByteArray] = []
var _height_load: PackedByteArray = PackedByteArray()
var _texture_assigned: bool = false

# Render-thread state below.
var _rd: RenderingDevice
var _frame: int = 0
# Real seconds since start (wraps every hour; ignores game speed and keeps running while
# paused): drives looks that should never speed up or freeze, like ore twinkles.
var _real_time: float = 0.0
var _fog_phase: int = 0
# The visibility image says "everything visible" (fog off) and needs no refill.
var _vis_filled: bool = false
var _world_tex: RID
var _height_tex: RID
var _color_tex: RID
# The lit picture shown on screen (light.glsl reads _color_tex and writes this).
var _lit_tex: RID
# Light from fire, blasts and beams at a quarter resolution, and its blur partner.
var _light_map_a: RID
var _light_map_b: RID
var _cost_tex: RID
var _dist_a: RID
var _dist_b: RID
# The sappers' flow field: cost with buildings as the goal, and its distance pair.
var _sap_cost_tex: RID
var _sap_dist_a: RID
var _sap_dist_b: RID
# Flyers' field: only bedrock blocks it (slice only, like the sappers').
const ROUTE_FIELDS: int = 2
# Alternate route fields, a/b per route (see routes_from_alive).
var _route_dist_a: Array[RID] = []
var _route_dist_b: Array[RID] = []
var _set_route_relax_ab: Array[RID] = []
var _set_route_relax_ba: Array[RID] = []
var _alive: int = 0
var _routes_on: bool = false
var _route_seed: int = 1
var _fly_cost_tex: RID
# The pixel horde's diggers' field: rock and buildings only a little dearer than open ground.
var _dig_cost_tex: RID
var _dig_dist_a: RID
var _dig_dist_b: RID
var _set_dig_relax_ab: RID
var _set_dig_relax_ba: RID
var _fly_dist_a: RID
var _fly_dist_b: RID
var _agents_buf: RID
var _damage_buf: RID
# Per turret slot: XP from blast and fire damage (hundredths) credited by the agents pass,
# moved into the turret record by the turrets pass.
var _xp_gain_buf: RID
# Recent mortar blasts (a ring), so the agents pass can credit blast and fire damage.
var _blasts_buf: RID
# Flying debris (a ring the agents pass fills; debris.glsl moves and lands it).
var _debris_buf: RID
var _bullets_buf: RID
var _p_bullets: RID
var _set_bullets: RID
# Building footprints (slot + 1 per pixel) and the damage enemies bite into each building.
var _occupancy_tex: RID
var _building_damage_buf: RID
# This tick's brush stroke centers (ivec2 each, MAX_PAINTS of them).
var _paints_buf: RID
# Per slot: the frame until which it is chilled (frost aura), and until which it is dark (EMP).
var _status_buf: RID
# What the CPU reads of every building slot (REPORT_BYTES each; Report in turrets.glsl).
var _report_buf: RID
# Per agent: its status timers and push (AGENT_STATUS_WORDS words).
var _agent_status_buf: RID
var _p_occupancy: RID
var _set_occupancy: RID
var _masks_buf: RID
var _p_masks: RID
var _set_masks: RID
var _p_debris: RID
var _set_debris: RID
var _bin_counts_buf: RID
var _bin_items_buf: RID
var _turrets_buf: RID
var _stats_buf: RID
# Fog of war: visibility in use, visibility being built, and the remembered terrain colors.
var _vis_tex: RID
var _vis_build_tex: RID
var _masks_countdown: int = 0 # Render thread: ticks until the next masks_read.
var _rock_read_sent: bool = false # Render thread: the last stats read took the rock cells.
var _masks_due: bool = false # Render thread: work the masks out and read them this tick.
# The finished real picture while fog is off (for sight_read).
var _sight_tex: RID
var _memory_tex: RID
var _shaders: Array[RID] = []
var _p_generate: RID
var _p_step: RID
var _p_render: RID
var _p_light: RID
var _set_light: RID
var _p_light_map: RID
var _set_light_map: RID
var _p_cost: RID
var _p_relax: RID
var _p_agents: RID
var _p_paint: RID
var _p_mark: RID
var _p_turret_init: RID
var _p_turrets: RID
var _p_collect: RID
var _p_extract: RID
var _p_fog: RID
var _set_generate: RID
var _set_step: RID
var _set_paint: RID
var _set_mark: RID
var _set_render: RID
var _set_cost: RID
var _set_relax_ab: RID
var _set_relax_ba: RID
var _set_sap_relax_ab: RID
var _set_sap_relax_ba: RID
var _set_fly_relax_ab: RID
var _set_fly_relax_ba: RID
var _set_agents: RID
var _set_turret_init: RID
var _set_turrets: RID
var _set_collect: RID
var _set_extract: RID
var _set_fog: RID


## Everything one simulation tick needs from the main thread.
# One Mark tool rectangle: the cells, and whether to mark (true) or clear them.
class MarkOp:
	var cells: Rect2i
	var on: bool

	func _init(rect: Rect2i, mark_on: bool) -> void:
		cells = rect
		on = mark_on


# What one tick delivered to building slots, kept until a readback includes it.
class TickAdds:
	var id: int
	var ammo: Dictionary[int, Vector2]
	var charges: Dictionary[int, float]
	var repairs: Dictionary[int, float]


# Turret records in neighboring slots, uploaded with one buffer_update.
class RecordRun:
	var slot: int # The first one.
	var bytes: PackedByteArray


# Brush strokes in a row with the same radius and material, painted by one dispatch.
class PaintBatch:
	var centers: PackedInt32Array = PackedInt32Array() # x, y of each stroke.
	var radius: int
	var material: int

	func count() -> int:
		return centers.size() >> 1


# One change to the pockets and vents round a spot (pockets.glsl POCKETS_STAMP, _TAP, _RELEASE).
class PocketStamp:
	var mode: int
	var at: Vector2
	var radius: float
	var deco: int # A DecoCatalog pocket or vent kind.

	func _init(new_mode: int, new_at: Vector2, new_radius: float, new_deco: int) -> void:
		mode = new_mode
		at = new_at
		radius = new_radius
		deco = new_deco


class TickInput:
	var dt: float
	var paints: Array[PaintBatch]
	var mark_ops: Array[MarkOp]
	var agents: int
	var turrets: int
	var reset_turrets: bool
	var record_runs: Array[RecordRun]
	var spawn_budget: PackedInt32Array
	var variant_uploads: Dictionary[int, PackedByteArray]
	var flow_view: bool
	var read_flow: bool # Read the distance field back this tick (flow_read).
	var regenerate: bool
	var preview: Vector4
	var fog: bool
	var sight: bool # Build the real fog picture even with fog off (someone listens to sight_read).
	var id: int
	var ammo_adds: Dictionary[int, Vector2]
	var repairs: Dictionary[int, float]
	var occupancy_dirty: bool
	var read_ammo: bool
	var view_only: bool
	var time: float
	var spawn_mode: int
	var spawn_at: Vector2
	var kill_all: bool
	var nest_place: int
	var nest_angle: float
	## Structure slot -> its agent record, written straight in (nests and dens in pockets).
	var structure_writes: Dictionary[int, PackedByteArray]
	## The cave plan for the generator (empty = not the underground world).
	var cave_bytes: PackedByteArray
	## The surface plan for the generator (empty = not the surface world).
	var region_bytes: PackedByteArray
	var site_bytes: PackedByteArray
	var routes: int
	var route_seed: int
	var probe: bool
	var probe_at: Vector2
	var probe_follow: int
	var world_load: Array[PackedByteArray]
	var height_load: PackedByteArray
	var element_writes: Dictionary[int, int]
	var element_adds: Dictionary[int, float]
	var status_writes: Array[Vector3]
	var bullets: bool
	var clear_bullets: bool
	var horde: bool # Run (or draw) the pixel horde this tick.
	var horde_spawns: Array[HordeLayer.SpawnRing]
	var horde_settings: HordeLayer.Settings
	var horde_kinds: Dictionary[int, PackedByteArray]
	var canopies: bool
	var cursor: Vector3 # Canopy reveal: x, y in world px, z = radius (0 = none).
	var pockets: bool # Check hazard pockets for bursting this tick.
	var den_hints: Array[Vector3] # Den cracks to stamp: x, y, z = 1 asleep / 0 awake.
	var pocket_stamps: Array[PocketStamp]


func _ready() -> void:
	relax_iterations += relax_iterations % 2
	RenderingServer.call_on_render_thread(_init_gpu)


func _exit_tree() -> void:
	memory_texture.texture_rd_rid = RID() # Overlay materials may outlive the texture freed below.
	RenderingServer.call_on_render_thread(_free_gpu)


func _process(_delta: float) -> void:
	_real_time = fmod(Time.get_ticks_msec() / 1000.0, 3600.0)
	if not _texture_assigned and _lit_tex.is_valid():
		texture.texture_rd_rid = _lit_tex
		memory_texture.texture_rd_rid = _memory_tex
		_texture_assigned = true
	# GPU timestamps become readable a few frames after they were captured, and most frames
	# have no sim tick, so look for them every frame.
	RenderingServer.call_on_render_thread(_report_gpu_time)
	if frozen and not paused:
		_run_tick(0.0, true)


# The sim runs in fixed steps of the physics tick rate, so fire and gas spread at the same
# speed whatever the frame rate is; game speed (Engine.time_scale) changes how many steps run.
func _physics_process(delta: float) -> void:
	var cost_start: int = Time.get_ticks_usec()
	if paused or frozen:
		_sim_time = 0.0
		FrameCosts.add(&"gpu_world_cpu", cost_start)
		return
	var step: float = 1.0 / Engine.physics_ticks_per_second
	_sim_time += delta
	var ticks: int = 0
	while _sim_time >= step * 0.999 and ticks < MAX_TICKS_PER_FRAME:
		_run_tick(step, false)
		_sim_time -= step
		ticks += 1
	if ticks == MAX_TICKS_PER_FRAME:
		_sim_time = 0.0 # Too far behind: drop the rest rather than spiral.
	FrameCosts.add(&"gpu_world_cpu", cost_start)


# Builds one tick's inputs and hands them to the render thread. A view-only tick (paused)
# draws the world as it is without simulating it.
func _run_tick(delta: float, view_only: bool) -> void:
	var tick: TickInput = TickInput.new()
	tick.view_only = view_only
	tick.time = _real_time
	tick.dt = delta
	tick.paints = _take_paints(_paint_queue)
	tick.mark_ops = _mark_queue.duplicate()
	tick.agents = agent_count
	tick.turrets = turret_count if use_turret_spiral else _placed_turrets
	tick.reset_turrets = _turrets_dirty
	tick.element_writes = _element_writes
	_element_writes = {}
	tick.status_writes = _status_writes
	_status_writes = []
	tick.spawn_budget = _pending_spawns
	_pending_spawns = _no_spawns()
	tick.variant_uploads = _variant_uploads
	_variant_uploads = {}
	tick.spawn_mode = spawn_mode
	tick.spawn_at = spawn_at
	tick.kill_all = _kill_all_requested
	_kill_all_requested = false
	tick.canopies = canopies
	# Every map: pockets come with the surface world, saved maps and test stamps (one deco read a
	# pixel when there are none).
	tick.pockets = not view_only and _tick_id % POCKET_TICKS == 0
	tick.den_hints = _den_hint_ops
	_den_hint_ops = []
	tick.cursor = Vector3(probe_at.x, probe_at.y, canopy_cursor_radius if probing else 0.0)
	if pixel_horde:
		tick.horde_settings = horde_settings()
		tick.horde_kinds = _horde_kind_uploads
		_horde_kind_uploads = {}
		if view_only:
			tick.horde = horde_alive > 0 or _horde_grace > 0
		else:
			# A tick takes MAX_SPAWN_RINGS rings; the rest wait for the next one.
			tick.horde_spawns = _horde_spawns.slice(0, HordeLayer.MAX_SPAWN_RINGS)
			HordeLayer.band(tick.horde_spawns, horde_max_stack)
			_horde_spawns = _horde_spawns.slice(HordeLayer.MAX_SPAWN_RINGS)
			if not tick.horde_spawns.is_empty():
				_horde_grace = HordeLayer.SPAWN_GRACE_TICKS
			tick.horde = horde_alive > 0 or _horde_grace > 0
			_horde_grace = maxi(_horde_grace - 1, 0)
		if _regenerate_requested or not _world_load.is_empty() or tick.kill_all:
			horde_alive = 0
			if not tick.kill_all:
				horde_spawned_total = 0
				horde_core_total = 0
				horde_killed_total = 0
	if _regenerate_requested or not _world_load.is_empty():
		_ticks_since_map = 0
		_rng.seed = hash([world_seed, "spawns"])
		structure_positions.clear()
		_den_hints.clear()
		# The same seed always lays out the same caves, so a saved map gets its plan back too.
		cave_layout = CaveLayout.generate(terrain, world_seed, world_size, clear_radius) if terrain.caves else null
		surface_layout = (SurfaceLayout.generate(terrain, world_seed, world_size, clear_radius)
			if terrain.surface_biomes and not terrain.caves else null)
		if _regenerate_requested and cave_layout != null:
			tick.cave_bytes = cave_layout.to_bytes(MAX_CAVE_SHAPES)
		if _regenerate_requested and surface_layout != null:
			tick.region_bytes = surface_layout.regions_to_bytes()
			tick.site_bytes = surface_layout.sites_to_bytes(MAX_SURFACE_SITES)
		if _regenerate_requested:
			var spots: Array[VentSpot] = terrain.vents.duplicate()
			if surface_layout != null:
				spots.append_array(surface_layout.vents)
			for spot: VentSpot in spots:
				place_vent(Vector2i.ONE * floori(world_size * 0.5) + spot.offset, spot.gas, spot.pocket_radius)
	elif not view_only:
		_ticks_since_map += 1
	tick.pocket_stamps = _pocket_stamps
	_pocket_stamps = []
	if not _regenerate_requested:
		_open_fronts(tick)
	var plan: StructureSites = surface_layout
	if cave_layout != null:
		plan = cave_layout
	if plan != null:
		_place_at_sites(tick, plan)
	elif not view_only and not _nest_requests.is_empty() and _ticks_since_map >= NEST_SETTLE_TICKS:
		# One nest a tick, taking turns while several wait.
		var slot: int = _nest_requests.keys()[_tick_id % _nest_requests.size()]
		tick.nest_place = slot + 1
		tick.nest_angle = _nest_requests[slot]
	# A saved map goes in after the generator has run (never in the same tick).
	if not _regenerate_requested and not _world_load.is_empty():
		tick.world_load = _world_load
		_world_load = []
	if not _regenerate_requested and not _height_load.is_empty():
		tick.height_load = _height_load
		_height_load = PackedByteArray()
	tick.flow_view = show_flow
	tick.read_flow = _flow_read_requested
	_flow_read_requested = false
	tick.routes = _route_count()
	tick.route_seed = _route_seed
	tick.regenerate = _regenerate_requested
	tick.preview = _preview
	tick.fog = fog_of_war
	tick.sight = fog_of_war or sight_read.get_connections().size() > 0
	tick.occupancy_dirty = _occupancy_dirty
	_occupancy_dirty = false
	tick.bullets = bullets
	tick.clear_bullets = _clear_bullets
	_clear_bullets = false
	tick.probe = probing or probe_follow >= 0
	tick.probe_at = probe_at
	tick.probe_follow = probe_follow
	if view_only:
		# Deliveries and mode changes wait for the next real tick (they belong to the sim).
		tick.id = _tick_id
		tick.ammo_adds = {}
		tick.element_adds = {}
		tick.repairs = {}
		tick.read_ammo = false
		_pending_spawns = tick.spawn_budget # Spawns wait too.
		tick.spawn_budget = _no_spawns()
	else:
		_tick_id += 1
		tick.id = _tick_id
		tick.ammo_adds = _ammo_adds
		tick.element_adds = _element_adds
		tick.repairs = _repairs
		if not (_ammo_adds.is_empty() and _element_adds.is_empty() and _repairs.is_empty()):
			var sent: TickAdds = TickAdds.new()
			sent.id = _tick_id
			sent.ammo = _ammo_adds
			sent.charges = _element_adds
			sent.repairs = _repairs
			_pending_adds.append(sent)
		if _records_waiting:
			_fold_adds(tick)
		_ammo_adds = {}
		_element_adds = {}
		_repairs = {}
		tick.read_ammo = not use_turret_spiral and _tick_id % AMMO_READ_TICKS == 0
	if _records_waiting:
		tick.record_runs = _record_runs(_records, _record_changed)
		_record_changed.fill(0)
		_records_waiting = false
	_mark_queue.clear()
	_regenerate_requested = false
	_turrets_dirty = false
	RenderingServer.call_on_render_thread(_gpu_frame.bind(tick))


## Debug, for playtests: up to [param limit] living agents as (x, y, kind). Reads the agent
## buffer back synchronously, which stalls the GPU: never call it during normal play.
func debug_living_agents(limit: int = 64) -> Array[Vector3]:
	var found: Array[Vector3] = []
	var data: PackedByteArray = _rd.buffer_get_data(_agents_buf, 0, agent_count * AGENT_BYTES)
	for i: int in agent_count:
		var base: int = i * AGENT_BYTES
		if data.decode_float(base + 16) > 0.0:
			found.append(Vector3(data.decode_float(base), data.decode_float(base + 4), data.decode_u32(base + 20)))
			if found.size() >= limit:
				break
	return found


## Living agents per variant slot, as "slot: count, average HP" (sync readback; playtests only).
func debug_variant_counts() -> Dictionary[int, String]:
	var counts: Dictionary[int, int] = {}
	var hp: Dictionary[int, float] = {}
	var data: PackedByteArray = _rd.buffer_get_data(_agents_buf, 0, agent_count * AGENT_BYTES)
	for i: int in agent_count:
		var base: int = i * AGENT_BYTES
		var agent_hp: float = data.decode_float(base + 16)
		if agent_hp > 0.0:
			var slot: int = data.decode_u32(base + 28)
			counts[slot] = counts.get(slot, 0) + 1
			hp[slot] = hp.get(slot, 0.0) + agent_hp
	var result: Dictionary[int, String] = {}
	for slot: int in counts:
		result[slot] = "%d, %.1f HP" % [counts[slot], hp[slot] / counts[slot]]
	return result


## The material of every cell in [param area] (world px, clipped to the world), row by row
## (sync readback of the whole world; tests and playtests only).
func debug_materials(area: Rect2i) -> PackedByteArray:
	var data: PackedInt32Array = _rd.texture_get_data(_world_tex, 0).to_int32_array()
	var clipped: Rect2i = area.intersection(Rect2i(0, 0, world_size, world_size))
	var materials: PackedByteArray = PackedByteArray()
	materials.resize(clipped.get_area())
	for y: int in clipped.size.y:
		for x: int in clipped.size.x:
			materials[y * clipped.size.x + x] = data[(clipped.position.y + y) * world_size + clipped.position.x + x] & 0xFF
	return materials


## Each pixel's biome id in [param area] (BiomeCatalog; CLASSIC off the surface world), row by
## row (sync readback: tests and debugging only).
func debug_biomes(area: Rect2i) -> PackedByteArray:
	return _debug_bytes(_biome_tex, area)


## Tests: replaces the whole height map with [param heights] on the next tick, materials left as
## they are. The bytes are the rg32f height image, row by row: per pixel the height in levels
## (r) and the dig floor (g), as two floats.
func debug_set_heights(heights: PackedByteArray) -> void:
	assert(heights.size() == world_size * world_size * 8, "one rg32f pixel per world pixel")
	_height_load = heights


## Tests: makes every pixel within [param radius] of [param center] a sealed hazard pocket of
## explosive gas ([param explosive]) or poison gas, whatever lies there (paint stone first for a
## pocket in rock). Applied after this tick's paints.
func debug_stamp_pocket(center: Vector2, radius: float, explosive: bool) -> void:
	_pocket_stamps.append(PocketStamp.new(POCKETS_STAMP, center, radius,
		DecoCatalog.POCKET_GAS if explosive else DecoCatalog.POCKET_POISON))


## Puts a vent of [param gas] with its middle on pixel [param cell], over a sealed pocket of
## [param pocket_radius] px (0 = none). It leaks for good, and only an extractor can be built on it. In
## rock it stays sealed until dug open. Applied after this tick's map and paints.
func place_vent(cell: Vector2i, gas: VentSpot.Gas, pocket_radius: float = 0.0) -> void:
	var at: Vector2 = Vector2(cell) + Vector2(0.5, 0.5)
	var explosive: bool = gas == VentSpot.Gas.EXPLOSIVE
	if pocket_radius > 0.0:
		debug_stamp_pocket(at, pocket_radius, explosive)
	_pocket_stamps.append(PocketStamp.new(POCKETS_STAMP, at, VENT_RADIUS, _vent_deco(gas)))


## An extractor was finished on the vent of [param gas] at [param at]: the sealed pocket round it
## drains without bursting. (The leak stops by itself while a building stands on the vent.)
func tap_vent(at: Vector2, gas: VentSpot.Gas) -> void:
	_pocket_stamps.append(PocketStamp.new(POCKETS_TAP, at, VENT_TAP_RADIUS, _vent_deco(gas)))


## The extractor on the vent of [param gas] at [param at] was wrecked: a burst of the gas fills the
## open ground round it, and fades like what a vent leaks.
func burst_vent(at: Vector2, gas: VentSpot.Gas) -> void:
	_pocket_stamps.append(PocketStamp.new(POCKETS_RELEASE, at, VENT_BURST_RADIUS, _vent_deco(gas)))


static func _vent_deco(gas: VentSpot.Gas) -> int:
	return DecoCatalog.VENT_GAS if gas == VentSpot.Gas.EXPLOSIVE else DecoCatalog.VENT_POISON


## Where deco of [param kinds] lies: the middle of each [param cell] px square holding any,
## nearest the core first (sync readback: tests and playtests only, e.g. to find pockets).
func debug_deco_spots(kinds: Array[int], cell: int = 32) -> Array[Vector2i]:
	var deco: PackedByteArray = _rd.texture_get_data(_deco_tex, 0)
	var found: Dictionary[Vector2i, bool] = {}
	for i: int in deco.size():
		if DecoCatalog.kind_of(deco[i]) in kinds:
			var at: Vector2i = Vector2i(i % world_size, floori(i / float(world_size)))
			found[Vector2i((Vector2(at) / cell).floor()) * cell + Vector2i.ONE * floori(cell * 0.5)] = true
	var spots: Array[Vector2i] = found.keys()
	var center: Vector2 = Vector2.ONE * world_size * 0.5
	spots.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return center.distance_squared_to(a) < center.distance_squared_to(b))
	return spots


## Each pixel's floor decoration in [param area] (DecoCatalog: kind in bits 0-4, variant in 5-7),
## row by row (sync readback: tests and debugging only).
func debug_deco(area: Rect2i) -> PackedByteArray:
	return _debug_bytes(_deco_tex, area)


# One byte per pixel of an r8 world image in [param area], row by row (sync readback).
## Share of the pixels in [param area] under a tree crown (whose trunk still stands), only
## counting pixels of [param biome] when it is 0 or more (sync readback: tests and playtests only).
func debug_canopy_share(area: Rect2i, biome: int = -1) -> float:
	var crowns: PackedInt32Array = _rd.texture_get_data(_canopy_tex, 0).to_int32_array()
	var cells: PackedInt32Array = _rd.texture_get_data(_world_tex, 0).to_int32_array()
	var biomes: PackedByteArray = _rd.texture_get_data(_biome_tex, 0)
	var clipped: Rect2i = area.intersection(Rect2i(0, 0, world_size, world_size))
	var counted: int = 0
	var covered: int = 0
	for y: int in range(clipped.position.y, clipped.end.y):
		for x: int in range(clipped.position.x, clipped.end.x):
			var i: int = y * world_size + x
			if biome >= 0 and biomes[i] != biome:
				continue
			counted += 1
			var crown: int = crowns[i]
			if crown == 0:
				continue
			# Offset to the trunk pixel: bits 1-4 dx + 7, 5-8 dy + 7 (canopy.glsl make_crown).
			var trunk: Vector2i = Vector2i(x + ((crown >> 1) & 15) - 7, y + ((crown >> 5) & 15) - 7)
			trunk = trunk.clamp(Vector2i.ZERO, Vector2i(world_size - 1, world_size - 1))
			var trunk_m: int = cells[trunk.y * world_size + trunk.x] & 0xFF
			if trunk_m == PixelMaterial.WOOD or trunk_m == PixelMaterial.FIRE:
				covered += 1
	return covered / float(counted) if counted > 0 else 0.0


func _debug_bytes(texture: RID, area: Rect2i) -> PackedByteArray:
	var data: PackedByteArray = _rd.texture_get_data(texture, 0)
	var clipped: Rect2i = area.intersection(Rect2i(0, 0, world_size, world_size))
	var ids: PackedByteArray = PackedByteArray()
	ids.resize(clipped.get_area())
	for y: int in clipped.size.y:
		for x: int in clipped.size.x:
			ids[y * clipped.size.x + x] = data[(clipped.position.y + y) * world_size + clipped.position.x + x]
	return ids


## Damage the stone and ore in [param area] has taken, in rock hit points (each cell's life
## byte is its share of ROCK_WEAR_UNITS worn, of its hardness's hit points; sync readback,
## tests only).
func debug_rock_wear(area: Rect2i) -> float:
	var worn: float = 0.0
	for cell: int in debug_cells(area):
		worn += PixelMaterial.rock_hp(cell) * ((cell >> 8) & 0xFF) / PixelMaterial.ROCK_WEAR_UNITS
	return worn


## How bright each pixel in [param area] is drawn by something that glows (beams, bullets, pulse
## rings: TAG_GLOW in common.glslinc), red + green + blue, 0-765; 0 = not glowing. Row by row,
## before lighting (sync readback, tests only).
func debug_glow(area: Rect2i) -> PackedInt32Array:
	var data: PackedByteArray = _rd.texture_get_data(_color_tex, 0)
	var clipped: Rect2i = area.intersection(Rect2i(0, 0, world_size, world_size))
	var glow: PackedInt32Array = PackedInt32Array()
	glow.resize(clipped.get_area())
	for y: int in clipped.size.y:
		for x: int in clipped.size.x:
			var at: int = ((clipped.position.y + y) * world_size + clipped.position.x + x) * 4
			if absi(data[at + 3] - 64) <= 2:
				glow[y * clipped.size.x + x] = data[at] + data[at + 1] + data[at + 2]
	return glow


## The raw cell values in [param area] (clipped to the map), row by row (sync readback, tests
## only): material in bits 0-7, life 8-15, shade 16-23, mark 24, hardness 25-26.
func debug_cells(area: Rect2i) -> PackedInt32Array:
	var data: PackedInt32Array = _rd.texture_get_data(_world_tex, 0).to_int32_array()
	var clipped: Rect2i = area.intersection(Rect2i(0, 0, world_size, world_size))
	var cells: PackedInt32Array = PackedInt32Array()
	cells.resize(clipped.get_area())
	for y: int in clipped.size.y:
		for x: int in clipped.size.x:
			cells[y * clipped.size.x + x] = data[(clipped.position.y + y) * world_size + clipped.position.x + x]
	return cells


## Debris on the ground: rubble and ore-bit pixels, the units they hold, and the biggest pile
## (sync readback of the whole world; playtests only).
func debug_debris_totals() -> Dictionary[String, int]:
	var data: PackedInt32Array = _rd.texture_get_data(_world_tex, 0).to_int32_array()
	var totals: Dictionary[String, int] = {"pixels": 0, "units": 0, "biggest": 0, "ore_units": 0, "essence_units": 0}
	for cell: int in data:
		var material: int = cell & 0xFF
		if PixelMaterial.is_debris(material):
			var pile: int = maxi((cell >> 8) & 0xFF, 1)
			totals["pixels"] += 1
			match material:
				PixelMaterial.RUBBLE:
					totals["units"] += pile
				PixelMaterial.ORE_BITS:
					totals["ore_units"] += pile
				_:
					totals["essence_units"] += pile
			totals["biggest"] = maxi(totals["biggest"], pile)
	return totals


## Bullets in flight (sync readback; perf tests and playtests only).
func debug_bullet_count() -> int:
	var data: PackedByteArray = _rd.buffer_get_data(_bullets_buf, 16, BULLET_SLOTS * BULLET_BYTES)
	var flying: int = 0
	for i: int in BULLET_SLOTS:
		if data.decode_u32(i * BULLET_BYTES + 20) > 0:
			flying += 1
	return flying


## Queues a filled circle of [param material] (a PixelMaterial id) at world pixel [param center].
func paint(center: Vector2i, radius: int, material: int) -> void:
	_queue_stroke(_paint_queue, center, radius, material)


## Queues marking the stone and ore in [param cells] for mining ([param on]) or clearing the
## marks there. Turrets dig only marked cells (when nothing else needs shooting).
func mark(cells: Rect2i, on: bool) -> void:
	if cells.has_area():
		_mark_queue.append(MarkOp.new(cells, on))


## Lets more dead agents respawn at the map edges (when not auto-respawning): [param counts]
## holds how many of each EnemyCatalog kind.
## Plain Swarm goes into the pixel horde instead (see [method routes_to_horde]), round the
## wave's site nests (or [member spawn_at] in SpawnMode.POINT).
func queue_spawns(counts: Array[int]) -> void:
	for index: int in mini(counts.size(), VARIANTS_PER_WAVE):
		var slot: int = _wave_slots[index] if index < _wave_slots.size() else _variant_base + index
		if counts[index] > 0 and _slot_goes_to_horde(slot) \
				and _spawn_wave_horde(counts[index], HordeLayer.kind_for(_slot_variants[slot][0])):
			continue
		_pending_spawns[slot] += counts[index]


## Loads a wave's enemy variants into the table: [param counts] in queue_spawns then index
## these. Waves alternate between the table's two halves, so stragglers of the last wave keep
## their own variant; a wave's boss takes the next of the WAVE_BOSS_SLOTS boss slots instead,
## so a slow boss still walking two waves later keeps its record (2026-12-23).
func set_variants(variants: Array[EnemyVariant], hp_scale: float, wave: int) -> void:
	_variant_base = (wave % 2) * VARIANTS_PER_WAVE
	spawn_mode = SpawnMode.SITES
	hazard_scale = sqrt(hp_scale) # Like bites: tougher waves burn harder.
	_route_seed = (world_seed * 7919 + wave * 104729) % 1000003 # New alternate routes each wave.
	_wave_slots.resize(mini(variants.size(), VARIANTS_PER_WAVE))
	for index: int in _wave_slots.size():
		var slot: int = _variant_base + index
		if variants[index].has(EnemyVariant.BOSS) and not variants[index].from_den:
			slot = WAVE_BOSS_BASE + _next_wave_boss
			_next_wave_boss = (_next_wave_boss + 1) % WAVE_BOSS_SLOTS
		_wave_slots[index] = slot
		_variant_uploads[slot] = _variant_bytes(variants[index], hp_scale)
		_slot_variants[slot] = [variants[index], hp_scale]
	# Each horde kind is the wave's Swarm of that element (named by its level in the hover), or one
	# made at the wave's level when the wave has none (a den's horde may still bring it).
	var level: int = 1
	var by_kind: Dictionary[int, EnemyVariant] = {}
	for variant: EnemyVariant in variants:
		level = maxi(level, variant.level)
		if routes_to_horde(variant):
			by_kind[HordeLayer.kind_for(variant)] = variant
	for kind: int in HordeLayer.KINDS_USED:
		var swarm: EnemyVariant = by_kind[kind] if by_kind.has(kind) else _horde_variant(kind)
		if not by_kind.has(kind):
			swarm.level = level
		set_horde_kind(kind, swarm, hp_scale)


# What horde kind [param kind] holds when no wave variant fills it: a plain digger or flyer, or a
# Swarm of that element.
static func _horde_variant(kind: int) -> EnemyVariant:
	if kind == HordeLayer.KIND_DIGGER:
		return EnemyVariant.new(EnemyCatalog.DIGGER)
	if kind == HordeLayer.KIND_FLYER:
		return EnemyVariant.new(EnemyCatalog.FLYER)
	var swarm: EnemyVariant = EnemyVariant.new(EnemyCatalog.SWARM)
	swarm.element = kind
	return swarm


## Where the wave's enemies spawn from now on: up to 3 directions from the core (radians,
## WavePlan.sites); none = anywhere in the outer land no building sees. [param nests] gives
## each site's nest slot (-1 = none): while that nest stands, its share spawns around it.
func set_spawn_sites(sites: PackedFloat32Array, nests: PackedInt32Array = PackedInt32Array()) -> void:
	spawn_sites = sites.slice(0, 3)
	_site_nests = 0
	for i: int in mini(nests.size(), spawn_sites.size()):
		if nests[i] >= 0:
			_site_nests |= (nests[i] + 1) << (8 * i)


## Puts nest [param slot] (0 to NEST_SLOTS - 1) on the map with [param hp], [param size] px
## across and [param worth] rubble in its death drop: out of sight, near [param angle] (a
## direction from the core). [signal structures_reported] says where it went.
func place_nest(slot: int, angle: float, hp: float, size: int, worth: float) -> void:
	if slot >= 0 and slot < NEST_SLOTS:
		_place_structure(slot, angle, structure_bytes(hp, size, worth, VF_NEST, NEST_COLOR))


## Opens front [param slot] (one of the nest slots) at [param at]: an unseen spot enemies enter
## the map round (FrontDirector picks it).
func place_front(slot: int, at: Vector2) -> void:
	if slot < 0 or slot >= NEST_SLOTS:
		return
	var record: PackedByteArray = structure_bytes(1.0, 1, 0.0, VF_FRONT, NEST_COLOR)
	_variant_uploads[VARIANT_SLOTS + slot] = record
	_structure_records[slot] = record
	_front_places[slot] = at


## Whether [param slot] is a front rather than a nest or den.
func is_front(slot: int) -> bool:
	return structure_positions.has(slot) and _structure_records.has(slot) \
		and (_structure_records[slot].decode_u32(12) >> 16) & VF_FRONT == VF_FRONT


## Puts den [param index] (0 to DEN_SLOTS - 1) on the map, asleep, like [method place_nest]
## (its structure slot is NEST_SLOTS + index).
func place_den(index: int, angle: float, hp: float, size: int, worth: float) -> void:
	if index >= 0 and index < DEN_SLOTS:
		_place_structure(NEST_SLOTS + index, angle, structure_bytes(hp, size, worth, VF_DEN, DEN_COLOR))


## Changes den [param index]'s look: awake (pouring out, its heart pulses), asleep, or
## [param empty] (a dull shell). Its HP stays as it is.
func set_den_state(index: int, hp: float, size: int, worth: float, awake: bool, empty: bool) -> void:
	if index < 0 or index >= DEN_SLOTS:
		return
	var color: Color = DEN_EMPTY_COLOR if empty else DEN_COLOR
	var slot: int = NEST_SLOTS + index
	if awake and _den_hints.has(slot):
		var at: Vector2 = _den_hints[slot]
		_den_hint_ops.append(Vector3(at.x, at.y, 0.0))
		_den_hints.erase(slot)
	_variant_uploads[VARIANT_SLOTS + NEST_SLOTS + index] = structure_bytes(hp, size, worth,
		VF_DEN | (VF_AWAKE if awake else 0) | (VF_EMPTY if empty else 0), color)


## Loads den horde group [param group] (0 to DEN_GROUPS - 1) with up to DEN_GROUP_SIZE
## [param variants] at [param hp_scale], spawning around den [param den_index].
func set_den_horde(group: int, variants: Array[EnemyVariant], hp_scale: float, den_index: int) -> void:
	if group < 0 or group >= DEN_GROUPS:
		return
	_den_of_group[group] = den_index
	for i: int in mini(variants.size(), DEN_GROUP_SIZE):
		_variant_uploads[WAVE_SLOTS + group * DEN_GROUP_SIZE + i] = _variant_bytes(variants[i], hp_scale,
			NEST_SLOTS + den_index + 1)
		_slot_variants[WAVE_SLOTS + group * DEN_GROUP_SIZE + i] = [variants[i], hp_scale]


## Spawns [param counts] (one per variant of horde group [param group]) around its den; plain
## Swarm pours out into the pixel horde.
func queue_den_spawns(group: int, counts: Array[int]) -> void:
	if group < 0 or group >= DEN_GROUPS:
		return
	for i: int in mini(counts.size(), DEN_GROUP_SIZE):
		var slot: int = WAVE_SLOTS + group * DEN_GROUP_SIZE + i
		if counts[i] > 0 and _slot_goes_to_horde(slot) and _den_of_group.has(group) \
				and _spawn_round_structure(NEST_SLOTS + _den_of_group[group], counts[i],
					HordeLayer.kind_for(_slot_variants[slot][0])):
			continue
		_pending_spawns[slot] += counts[i]


## Whether [param variant] comes as pixel horde stacks rather than agents (phase E): a Swarm
## (1 px, plain or one of the four enemy elements) or a plain digger or flyer at its kind's size (a pixel in
## the horde); no affix, not a still test target.
static func routes_to_horde(variant: EnemyVariant) -> bool:
	if variant == null or variant.size != EnemyCatalog.SIZES[variant.kind]:
		return false
	var body_ok: bool = (variant.kind == EnemyCatalog.SWARM and variant.element >= ElementCatalog.NONE
		and variant.element <= ElementCatalog.ACID) \
		or ((variant.kind == EnemyCatalog.DIGGER or variant.kind == EnemyCatalog.FLYER)
			and variant.element == ElementCatalog.NONE)
	return body_ok and variant.affixes == 0 \
		and not variant.still and variant.essence == 0


func _slot_goes_to_horde(slot: int) -> bool:
	return pixel_horde and not auto_respawn and _slot_variants.has(slot) and routes_to_horde(_slot_variants[slot][0])


# A wave's horde share: split over the current sites' nests (each must stand and be open), or
# round spawn_at in SpawnMode.POINT. False = no spot known (map edges, sites without a nest):
# the caller spawns agents, which find their own spots.
func _spawn_wave_horde(count: int, kind: int) -> bool:
	if spawn_mode == SpawnMode.POINT:
		spawn_horde(spawn_at, count, kind)
		return true
	if spawn_mode != SpawnMode.SITES or spawn_sites.is_empty():
		return false
	var nests: Array[int] = []
	for i: int in spawn_sites.size():
		var slot: int = ((_site_nests >> (8 * i)) & 0xFF) - 1
		if slot < 0 or not _structure_spawns(slot):
			return false
		nests.append(slot)
	# Even shares; the remainder goes to sites picked at random.
	var share: int = floori(count / float(nests.size()))
	var extra: int = count - share * nests.size()
	for i: int in nests.size():
		var n: int = share + (1 if _rng.randi_range(0, nests.size() - 1 - i) < extra else 0)
		extra -= n - share
		if n > 0:
			_spawn_round_structure(nests[i], n, kind)
	return true


# Whether enemies can pour out round structure [param slot]: placed, standing and open.
func _structure_spawns(slot: int) -> bool:
	return structure_positions.has(slot) and open_structures & (1 << slot) != 0


# Queues [param count] horde enemies of [param kind] in a ring round structure [param slot] (just
# outside its body, NEST_RING wide like agents spawn; wider for a big batch); false if it can't spawn.
func _spawn_round_structure(slot: int, count: int, kind: int = HordeLayer.KIND_PLAIN) -> bool:
	if not pixel_horde or not _structure_spawns(slot):
		return false
	var size: int = _structure_records[slot].decode_u32(12) & 0xFF if _structure_records.has(slot) else 4
	var inner: float = size * 0.5 + 1.0
	var at: Vector2 = structure_positions[slot]
	var cap: int = mini(horde_max_stack, HordeLayer.cap_of(kind))
	# Batches of one kind for the same spot in one tick share a ring.
	for ring: HordeLayer.SpawnRing in _horde_spawns:
		if ring.at == at and ring.kind == kind:
			ring.count += count
			ring.radius = HordeLayer.ring_radius(inner, HORDE_NEST_RING, ring.count, cap)
			return true
	_horde_spawns.append(HordeLayer.SpawnRing.new(at,
		HordeLayer.ring_radius(inner, HORDE_NEST_RING, count, cap), inner, count, kind, HORDE_NEST_RING))
	return true


## Spawns den [param index]'s [param boss] (at [param hp_scale]) around it, in the den's own
## boss slot (DEN_BOSS_BASE + index): the den must still stand this tick.
func release_den_boss(index: int, boss: EnemyVariant, hp_scale: float) -> void:
	if index < 0 or index >= DEN_SLOTS:
		return
	var slot: int = DEN_BOSS_BASE + index
	_variant_uploads[slot] = _variant_bytes(boss, hp_scale, NEST_SLOTS + index + 1)
	_slot_variants[slot] = [boss, hp_scale]
	_pending_spawns[slot] += 1


func _place_structure(slot: int, angle: float, record: PackedByteArray) -> void:
	_variant_uploads[VARIANT_SLOTS + slot] = record
	_structure_records[slot] = record
	_nest_requests[slot] = angle


# The cave and surface worlds: every waiting nest and den goes straight to a spot of the map's
# plan (a cave pocket, the first nest into the one past the shell; a surface clearing), its
# agent record written in this tick, and is reported placed like the GPU's own placements.
func _place_at_sites(tick: TickInput, plan: StructureSites) -> void:
	if _nest_requests.is_empty():
		return
	var placed: Dictionary[int, Vector2] = {}
	var slots: Array[int] = _nest_requests.keys()
	slots.sort()
	for slot: int in slots:
		var at: Vector2 = plan.claim(slot, _nest_requests[slot], slot < NEST_SLOTS)
		if at == Vector2.INF:
			push_warning("No free site left for structure %d" % slot)
			_nest_requests.erase(slot)
			continue
		tick.structure_writes[slot] = _structure_agent(slot, at)
		placed[slot] = at
		if slot >= NEST_SLOTS and plan == surface_layout:
			_den_hints[slot] = at
			tick.den_hints.append(Vector3(at.x, at.y, 1.0))
	# Cleared now: several ticks can run before the deferred report.
	_nest_requests.clear()
	_on_nests_read.call_deferred(0, placed)


# Opens the fronts asked for since the last tick at their spots.
func _open_fronts(tick: TickInput) -> void:
	if _front_places.is_empty():
		return
	for slot: int in _front_places:
		tick.structure_writes[slot] = _structure_agent(slot, _front_places[slot])
	_on_nests_read.call_deferred(0, _front_places)
	_front_places = {}


# The agent record of structure [param slot] standing at [param at].
func _structure_agent(slot: int, at: Vector2) -> PackedByteArray:
	var hp: float = _structure_records[slot].decode_float(0)
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(AGENT_BYTES)
	bytes.encode_float(0, at.x)
	bytes.encode_float(4, at.y)
	bytes.encode_float(8, hp) # dir.x: the max HP it was built with (see run_nest).
	bytes.encode_float(16, hp)
	bytes.encode_u32(20, EnemyCatalog.MULTIPIXEL)
	bytes.encode_u32(24, hash([world_seed, slot]))
	bytes.encode_u32(28, VARIANT_SLOTS + slot)
	return bytes


# Enemy buildings live in the game only (the perf scene's auto-respawn uses every agent).
# Counters, structure positions and the heat cells.
func _stats_words() -> int:
	return _rock_start() + _heat_side() * _heat_side() # Then the rock cells.


# Heat cells, drop cells and the drops flag come first: cleared every tick.
func _rock_start() -> int:
	return STATS_COUNT + _heat_side() * _heat_side() * 2 + 1


func _heat_side() -> int:
	return ceili(world_size / float(HEAT_CELL))


func _structure_slots() -> int:
	return 0 if use_turret_spiral or auto_respawn else STRUCTURE_SLOTS


# Alternate route fields in use now (hysteresis so they don't flicker at the threshold).
func _route_count() -> int:
	if routes_from_alive <= 0 or not _buildings_block():
		return 0
	if _alive >= routes_from_alive:
		_routes_on = true
	elif _alive < routes_from_alive * 0.7:
		_routes_on = false
	return ROUTE_FIELDS if _routes_on else 0


func _set_alive(alive: int) -> void:
	_alive = alive


## Living agents at the last stats readback (without the pixel horde: see [member horde_alive]).
func agents_alive() -> int:
	return _alive


## An enemy building's variant record: a multipixel-kind body (ground turrets target it) that never
## moves, takes full damage of every type and never reaches the core; [param flags] are VF_*.
static func structure_bytes(hp: float, size: int, worth: float, flags: int, color: Color) -> PackedByteArray:
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(VARIANT_BYTES)
	bytes.encode_float(0, hp)
	bytes.encode_u32(8, EnemyCatalog.MULTIPIXEL)
	bytes.encode_u32(12, clampi(size, 1, 255) | (flags << 16))
	for i: int in 4:
		bytes.encode_float(16 + i * 4, 1.0)
	bytes.encode_float(32, color.r)
	bytes.encode_float(36, color.g)
	bytes.encode_float(40, color.b)
	bytes.encode_float(44, 1.0)
	bytes.encode_float(48, worth)
	bytes.encode_float(52, 1.0)
	return bytes


# The agents pass's sites vec4: three angles, then how many are used.
func _sites_push() -> Array:
	var values: Array = [0.0, 0.0, 0.0, float(spawn_sites.size())]
	for i: int in spawn_sites.size():
		values[i] = spawn_sites[i]
	return values


## Debug sandbox: spawns [param count] of [param variant] (at [param hp_scale]) where
## [param mode] says ([param at] for SpawnMode.POINT). Custom spawns take the variant slots in
## turn, so enemies from recent spawns keep their own variant.
func spawn_custom(variant: EnemyVariant, hp_scale: float, count: int, mode: SpawnMode, at: Vector2) -> void:
	var slot: int = _sandbox_slot
	_sandbox_slot = (_sandbox_slot + 1) % WAVE_SLOTS
	_variant_uploads[slot] = _variant_bytes(variant, hp_scale)
	_slot_variants[slot] = [variant, hp_scale]
	_pending_spawns[slot] += count
	spawn_mode = mode
	spawn_at = at


## The enemy variant in variant table [param slot] (as ProbeResult.Enemy.variant_slot names
## it), or null.
func variant_in_slot(slot: int) -> EnemyVariant:
	return _slot_variants[slot][0] if _slot_variants.has(slot) else null


## The wave HP scale variant table [param slot] was loaded with (1.0 if unknown).
func hp_scale_in_slot(slot: int) -> float:
	return _slot_variants[slot][1] if _slot_variants.has(slot) else 1.0


## Removes every enemy at once (no drops).
func kill_all() -> void:
	_kill_all_requested = true


## Pixel horde: queues [param count] enemies of horde [param kind] (plain, or an element id) in a
## disk at world pixel [param at] (the disk grows with the count, about half full). Needs pixel_horde.
func spawn_horde(at: Vector2, count: int, kind: int = HordeLayer.KIND_PLAIN) -> void:
	if pixel_horde and count > 0:
		var cap: int = mini(horde_max_stack, HordeLayer.cap_of(kind))
		_horde_spawns.append(HordeLayer.SpawnRing.new(at, HordeLayer.spawn_radius(count, cap), 0.0, count, kind))


## Pixel horde: horde kind [param kind] (HordeLayer.KIND_PLAIN or an element id) takes
## [param variant]'s HP, resists, worth, core damage and bite at [param hp_scale].
func set_horde_kind(kind: int, variant: EnemyVariant, hp_scale: float) -> void:
	_horde_kind_uploads[kind] = HordeLayer.kind_bytes(variant, hp_scale)
	_horde_kind_variants[kind] = [variant, hp_scale]


## What horde kind [param kind] holds now (for hover texts), or null.
func horde_kind_variant(kind: int) -> EnemyVariant:
	return _horde_kind_variants[kind][0] if _horde_kind_variants.has(kind) else null


## The wave HP scale horde kind [param kind] was loaded with (1.0 if unknown).
func horde_kind_hp_scale(kind: int) -> float:
	return _horde_kind_variants[kind][1] if _horde_kind_variants.has(kind) else 1.0


## Debug (tests and playtests): the ground of [param area] gets horde status [param status]
## (StatusCatalog ids) for [param seconds]; its other statuses and pushes there are cleared.
func debug_set_horde_status(area: Rect2i, status: int, seconds: float) -> void:
	if pixel_horde:
		var ticks: int = ceili(seconds * Engine.physics_ticks_per_second)
		RenderingServer.call_on_render_thread(func() -> void:
			if _horde != null:
				_horde.debug_set_status(area, status, ticks))


## Debug (tests and playtests): a shockwave like a Charge's at world pixel [param at]: the stacks
## within [param radius] are pushed outward for [param seconds].
func debug_horde_shock(at: Vector2i, radius: int, seconds: float = 0.25) -> void:
	if pixel_horde:
		var ticks: int = ceili(seconds * Engine.physics_ticks_per_second)
		RenderingServer.call_on_render_thread(func() -> void:
			if _horde != null:
				_horde.debug_push(at, radius, ticks))


## Debug (sync readback; tests and playtests only): pixels of [param area] carrying each horde
## ground status (keys from StatusCatalog names, lower case) plus "pushed" and "shock".
func debug_horde_status(area: Rect2i) -> Dictionary[String, int]:
	var counts: Dictionary[String, int] = {"pushed": 0, "shock": 0}
	for status: int in StatusCatalog.count():
		counts[StatusCatalog.NAMES[status].to_lower()] = 0
	if _horde == null:
		return counts
	var words: PackedInt32Array = _horde.debug_status(area)
	for i: int in range(0, words.size(), HordeLayer.STATUS_WORDS):
		for status: int in StatusCatalog.count():
			if (words[i + (status >> 2)] >> ((status % 4) * 8)) & 0xFF > 0:
				counts[StatusCatalog.NAMES[status].to_lower()] += 1
		var push: int = words[i + 1] >> HordeLayer.PUSH_SHIFT
		if push & 0xFF > 0:
			counts["pushed"] += 1
			if (push >> 8) & HordeLayer.PUSH_STRONG != 0:
				counts["shock"] += 1
	return counts


## The horde's knobs as this tick's passes take them.
func horde_settings() -> HordeLayer.Settings:
	var settings: HordeLayer.Settings = HordeLayer.Settings.new()
	settings.max_stack = horde_max_stack
	settings.move_chance = horde_move_chance
	settings.move_share = horde_move_share
	settings.crowd = horde_crowd
	settings.jitter = horde_jitter
	settings.salvage_scale = salvage_scale
	settings.ore_drop_scale = ore_drop_scale
	settings.look = horde_look
	return settings


## Debug (sync readback; tests and playtests only): horde stacks over [param area], or the whole
## map, in every layer: "stacks", "enemies", "biggest", and enemies per layer in "ground", "air"
## and "under" (hidden diggers).
func debug_horde(area: Rect2i = Rect2i()) -> Dictionary[String, int]:
	var totals: Dictionary[String, int] = {"stacks": 0, "enemies": 0, "biggest": 0, "ground": 0, "air": 0, "under": 0}
	if _horde == null:
		return totals
	var data: PackedInt32Array = _horde.debug_cells()
	var clipped: Rect2i = Rect2i(0, 0, world_size, world_size)
	if area.has_area():
		clipped = area.intersection(clipped)
	var layer_names: Array[String] = ["ground", "air", "under"]
	for layer: int in HordeLayer.LAYERS:
		var base: int = layer * world_size * world_size
		for y: int in range(clipped.position.y, clipped.end.y):
			for x: int in range(clipped.position.x, clipped.end.x):
				var count: int = data[base + y * world_size + x] & 0xFF
				if count > 0:
					totals["stacks"] += 1
					totals["enemies"] += count
					totals[layer_names[layer]] += count
					totals["biggest"] = maxi(totals["biggest"], count)
	return totals


## Writes the world and its heights to [param path] with [param meta] (MapFile.meta);
## [signal map_saved] says when it is done.
func save_map(path: String, meta: Dictionary) -> void:
	RenderingServer.call_on_render_thread(_save_map.bind(path, meta))


## Replaces the generated world with a saved one (MapFile.read) once generation has run.
## [param biome] is the biome image (empty for a map saved before biomes: the classic palette),
## [param deco] the floor decoration (empty for a map saved before it: bare floor).
func load_world(world: PackedByteArray, heights: PackedByteArray, biome: PackedByteArray = PackedByteArray(),
		deco: PackedByteArray = PackedByteArray()) -> void:
	var pixels: int = world_size * world_size
	if biome.size() != pixels:
		biome = PackedByteArray()
		biome.resize(pixels)
		biome.fill(BiomeCatalog.CLASSIC)
	if deco.size() != pixels:
		deco = PackedByteArray()
		deco.resize(pixels)
	_world_load = [world, heights, biome, deco]


# One variant record (Variant in common.glslinc).
static func _variant_bytes(variant: EnemyVariant, hp_scale: float, home: int = 0) -> PackedByteArray:
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(VARIANT_BYTES)
	bytes.encode_float(0, variant.max_hp(hp_scale))
	bytes.encode_float(4, variant.speed())
	bytes.encode_u32(8, variant.kind)
	# Size, element, flags, and the agent + 1 it spawns around (home_of in common.glslinc).
	bytes.encode_u32(12, variant.size | (variant.element << 8) | (variant.gpu_flags() << 16) | (home << 24))
	var resist: Vector4 = variant.resist()
	for i: int in 4:
		bytes.encode_float(16 + i * 4, resist[i])
	var color: Color = variant.color()
	bytes.encode_float(32, color.r)
	bytes.encode_float(36, color.g)
	bytes.encode_float(40, color.b)
	bytes.encode_float(44, variant.fire_damage())
	bytes.encode_float(48, variant.worth(hp_scale))
	# An essence carrier (VF_ESSENCE) holds its essence here instead of an ore chance.
	bytes.encode_float(52, float(variant.essence) if variant.essence > 0 else variant.ore_drop())
	bytes.encode_u32(56, variant.core_damage())
	bytes.encode_float(60, variant.bite(hp_scale))
	return bytes


static func _no_spawns() -> PackedInt32Array:
	var counts: PackedInt32Array = PackedInt32Array()
	counts.resize(VARIANT_SLOTS)
	return counts


## Puts a built building of [param kind] (a BuildingCatalog id) in GPU slot [param slot] with
## [param ammo] shots (a transmitter: rubble, plus [param ore]), its XP and
## [param wear] (damage taken), and clears the ground under it. Also used to move one: a
## turret's cooldown restarts. Utility buildings live in the same buffer: the turrets pass only
## draws them, and fog uses their sight.
func set_turret(slot: int, at: Vector2, kind: int, ammo: float = 0.0, ore: float = 0.0, xp: float = 0.0,
		wear: float = 0.0) -> void:
	if slot < 0 or slot >= max_turrets:
		return
	var at_byte: int = _stage_record(slot)
	_records.encode_float(at_byte, at.x)
	_records.encode_float(at_byte + 4, at.y)
	_records.encode_float(at_byte + 8, BuildingCatalog.RANGES[kind])
	_records.encode_float(at_byte + 12, 0.5) # First shot after half a second.
	_records.encode_u32(at_byte + 16, kind)
	_records.encode_u32(at_byte + MODE_OFFSET, 0) # Turrets: targeting rule (0 closest).
	_records.encode_u32(at_byte + 24, BuildingCatalog.WHITELISTS[kind])
	_records.encode_float(at_byte + 28, BuildingCatalog.SIGHTS[kind])
	_records.encode_float(at_byte + STORES_OFFSET, ammo)
	_records.encode_float(at_byte + STORES_OFFSET + 4, ore)
	_records.encode_float(at_byte + MAGAZINE_OFFSET, BuildingCatalog.MAGAZINES[kind])
	_records.encode_float(at_byte + WEAR_OFFSET, wear)
	_records.encode_float(at_byte + MAX_HP_OFFSET, BuildingCatalog.HP[kind])
	_records.encode_float(at_byte + XP_OFFSET, xp)
	_records.encode_u32(at_byte + ELEMENT_OFFSET, _turret_elements.get(slot, ElementCatalog.NONE))
	_element_writes.erase(slot)
	_element_adds.erase(slot) # The new record starts with no charges.
	_ammo_adds.erase(slot)
	_repairs.erase(slot)
	_occupancy_dirty = true
	_placed_turrets = maxi(_placed_turrets, slot + 1)
	paint(Vector2i(at.floor()), 2, PixelMaterial.EMPTY)


## Makes the shots of the turret in GPU slot [param slot] carry [param element] (an
## ElementCatalog id; NONE = plain) from the next tick on, while it has element charges (see
## [method add_element_shots]); it stays through moves until the slot is cleared. A refinery's
## aura sets it (Buildings), and the debug panel.
func set_turret_element(slot: int, element: int) -> void:
	if slot < 0 or slot >= max_turrets:
		return
	if element == ElementCatalog.NONE:
		_turret_elements.erase(slot)
	else:
		_turret_elements[slot] = element
	if _record_waits(slot):
		_records.encode_u32(slot * TURRET_BYTES + ELEMENT_OFFSET, element)
	else:
		_element_writes[slot] = element


## The element the turret in [param slot] fires (ElementCatalog id).
func turret_element(slot: int) -> int:
	return _turret_elements.get(slot, ElementCatalog.NONE)


## Gives the turret in [param slot] [param shots] element charges on the next tick: each combat
## shot spends one, carrying its element (a refinery's aura; the debug panel gives plenty).
func add_element_shots(slot: int, shots: float) -> void:
	if slot >= 0 and slot < max_turrets:
		_element_adds[slot] = _element_adds.get(slot, 0.0) + shots


## Gives enemy [param agent] (an agent index) [param status] (a StatusCatalog id) for
## [param seconds] from the next tick on (tests and debugging; turrets give statuses on the GPU).
func debug_set_status(agent: int, status: int, seconds: float) -> void:
	if agent >= 0 and agent < max_agents and status >= 0 and status < StatusCatalog.count():
		_status_writes.append(Vector3(agent, status, seconds))


## Adds [param shots] to the turret in [param slot] on the next tick (an ammo delivery), and
## [param ore] to a transmitter's ore store. Negative amounts take from the stores (shipments).
func add_ammo(slot: int, shots: float, ore: float = 0.0) -> void:
	if slot < 0 or slot >= max_turrets:
		return
	_ammo_adds[slot] = _ammo_adds.get(slot, Vector2.ZERO) + Vector2(shots, ore)


## Takes [param hp] of wear off the building in [param slot] on the next tick (a repair).
func add_repair(slot: int, hp: float) -> void:
	if slot < 0 or slot >= max_turrets:
		return
	_repairs[slot] = _repairs.get(slot, 0.0) + hp


# Starts a new, all zero record for [param slot] that goes up with the next tick. Returns its
# first byte in _records.
func _stage_record(slot: int) -> int:
	if _records.is_empty():
		_records.resize(max_turrets * TURRET_BYTES)
		_record_changed.resize(max_turrets)
	var start: int = slot * TURRET_BYTES
	for at: int in range(start, start + TURRET_BYTES, 8):
		_records.encode_u64(at, 0)
	_record_changed[slot] = 1
	_records_waiting = true
	return start


# Whether [param slot] has a new record waiting for upload.
func _record_waits(slot: int) -> bool:
	return _records_waiting and _record_changed[slot] == 1


# Puts [param tick]'s deliveries for slots with a new record into those records; the tick keeps
# only the others, which are uploaded one by one.
func _fold_adds(tick: TickInput) -> void:
	var ammo_left: Dictionary[int, Vector2] = {}
	for slot: int in tick.ammo_adds:
		var adds: Vector2 = tick.ammo_adds[slot]
		if _record_changed[slot] == 1:
			_records.encode_float(slot * TURRET_BYTES + ADDS_OFFSET, adds.x)
			_records.encode_float(slot * TURRET_BYTES + ADDS_OFFSET + 4, adds.y)
		else:
			ammo_left[slot] = adds
	tick.ammo_adds = ammo_left
	var charges_left: Dictionary[int, float] = {}
	for slot: int in tick.element_adds:
		if _record_changed[slot] == 1:
			_records.encode_float(slot * TURRET_BYTES + ELEMENT_ADD_OFFSET, tick.element_adds[slot])
		else:
			charges_left[slot] = tick.element_adds[slot]
	tick.element_adds = charges_left


# Cuts the changed records ([param changed] is 1) out of [param records], neighbors together, so
# a big base goes up in a few buffer updates instead of one per building (2026-12-28).
static func _record_runs(records: PackedByteArray, changed: PackedByteArray) -> Array[RecordRun]:
	var runs: Array[RecordRun] = []
	var start: int = changed.find(1)
	while start >= 0:
		var end: int = changed.find(0, start)
		if end < 0:
			end = changed.size()
		var run: RecordRun = RecordRun.new()
		run.slot = start
		run.bytes = records.slice(start * TURRET_BYTES, end * TURRET_BYTES)
		runs.append(run)
		start = changed.find(1, end) if end < changed.size() else -1
	return runs


# Adds a brush stroke to [param queue]: to its last batch when that one paints the same (strokes
# of a batch may overlap, they write the same material), else as a new batch, so strokes keep
# their order.
static func _queue_stroke(queue: Array[PaintBatch], center: Vector2i, radius: int, material: int) -> void:
	var batch: PaintBatch = null if queue.is_empty() else queue[-1]
	if batch == null or batch.radius != radius or batch.material != material or batch.count() >= MAX_GROUPS:
		batch = PaintBatch.new()
		batch.radius = radius
		batch.material = material
		queue.append(batch)
	batch.centers.append(center.x)
	batch.centers.append(center.y)


# Takes the batches one tick can paint (MAX_PAINTS strokes) off the front of [param queue].
static func _take_paints(queue: Array[PaintBatch]) -> Array[PaintBatch]:
	var taken: Array[PaintBatch] = []
	var strokes: int = 0
	for batch: PaintBatch in queue:
		strokes += batch.count()
		if strokes > MAX_PAINTS:
			break
		taken.append(batch)
	queue.assign(queue.slice(taken.size()))
	return taken


## Empties GPU slot [param slot]: the turrets pass skips it.
func clear_turret(slot: int) -> void:
	if slot < 0 or slot >= _placed_turrets:
		return
	_records.encode_u32(_stage_record(slot) + 16, TURRET_NONE)
	_turret_elements.erase(slot)
	_element_writes.erase(slot)
	_element_adds.erase(slot)
	_ammo_adds.erase(slot)
	_repairs.erase(slot)
	_occupancy_dirty = true


## Shows what a turret of [param kind] at [param at] could hit: its range on each tier of
## ground, with spots hidden by hills darkened. A [param kind] of -1 hides the preview.
func set_preview(at: Vector2, kind: int) -> void:
	if kind < 0 or kind == BuildingCatalog.GENERATOR:
		_preview = Vector4.ZERO
		return
	if kind == BuildingCatalog.TRANSMITTER:
		_preview = Vector4(at.x, at.y, link_range, PREVIEW_FLAT)
		return
	var mode: int = PREVIEW_SIGHT
	if kind == BuildingCatalog.MORTAR:
		mode = PREVIEW_LOBBED
	elif kind == BuildingCatalog.PULSE:
		mode = PREVIEW_FLAT # Ignores hills.
	var reach: float = BuildingCatalog.RANGES[kind]
	if BuildingCatalog.is_turret(kind):
		reach *= turret_range_scale[kind]
	_preview = Vector4(at.x, at.y, reach, mode)


## Sets the light the lighting pass uses: [param direction] toward the light (x east, y south,
## z up), [param color] with its strength in alpha, the [param ambient] sky light and the
## buildings' [param glow] (strength in alpha) and how far into the night it is ([param night],
## 0 by day to 1 at night).
func set_light(direction: Vector3, color: Color, ambient: Color, glow: Color, night: float) -> void:
	light_direction = direction
	light_color = color
	ambient_light = ambient
	building_glow = glow
	night_share = night


# Bytes of the regions buffer: room for the grid at the smallest region size.
func _regions_bytes() -> int:
	var cells: int = ceili(world_size / MIN_REGION_SIZE)
	return cells * cells * SurfaceLayout.REGION_BYTES


func regenerate(new_seed: int) -> void:
	world_seed = new_seed
	_regenerate_requested = true


## Asks for the distance field once: flow_read brings it a tick or two later (also while paused).
func request_flow_read() -> void:
	_flow_read_requested = true


func flow_size() -> int:
	return floori(world_size / float(cell_px))


func bins_per_side() -> int:
	return floori(world_size / float(bin_px))


# --- Render thread ---------------------------------------------------------

func _init_gpu() -> void:
	_rd = RenderingServer.get_rendering_device()
	# CAN_COPY_FROM lets debugging read any texture back with texture_get_data.
	var storage: int = (RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_CAN_UPDATE_BIT
		| RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT)
	_world_tex = _make_texture(world_size, RenderingDevice.DATA_FORMAT_R32_UINT, storage, PackedByteArray())
	_height_tex = _make_texture(world_size, RenderingDevice.DATA_FORMAT_R32G32_SFLOAT, storage, PackedByteArray())
	_color_tex = _make_texture(world_size, RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM,
		storage | RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT,
		PackedByteArray())
	_lit_tex = _make_texture(world_size, RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM,
		storage | RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT, PackedByteArray())
	var map_size: int = ceili(world_size / float(LIGHT_MAP_CELL))
	_light_map_a = _make_texture(map_size, RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT, storage, PackedByteArray())
	_light_map_b = _make_texture(map_size, RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT, storage, PackedByteArray())
	var fs: int = flow_size()
	var inf_cells: PackedFloat32Array = PackedFloat32Array()
	inf_cells.resize(fs * fs)
	inf_cells.fill(INF_DIST)
	var inf_bytes: PackedByteArray = inf_cells.to_byte_array()
	_cost_tex = _make_texture(fs, RenderingDevice.DATA_FORMAT_R32_SFLOAT, storage, inf_bytes)
	_dist_a = _make_texture(fs, RenderingDevice.DATA_FORMAT_R32_SFLOAT, storage, inf_bytes)
	_dist_b = _make_texture(fs, RenderingDevice.DATA_FORMAT_R32_SFLOAT, storage, inf_bytes)
	_sap_cost_tex = _make_texture(fs, RenderingDevice.DATA_FORMAT_R32_SFLOAT, storage, inf_bytes)
	_sap_dist_a = _make_texture(fs, RenderingDevice.DATA_FORMAT_R32_SFLOAT, storage, inf_bytes)
	_sap_dist_b = _make_texture(fs, RenderingDevice.DATA_FORMAT_R32_SFLOAT, storage, inf_bytes)
	_fly_cost_tex = _make_texture(fs, RenderingDevice.DATA_FORMAT_R32_SFLOAT, storage, inf_bytes)
	_dig_cost_tex = _make_texture(fs, RenderingDevice.DATA_FORMAT_R32_SFLOAT, storage, inf_bytes)
	_dig_dist_a = _make_texture(fs, RenderingDevice.DATA_FORMAT_R32_SFLOAT, storage, inf_bytes)
	_dig_dist_b = _make_texture(fs, RenderingDevice.DATA_FORMAT_R32_SFLOAT, storage, inf_bytes)
	_fly_dist_a = _make_texture(fs, RenderingDevice.DATA_FORMAT_R32_SFLOAT, storage, inf_bytes)
	_fly_dist_b = _make_texture(fs, RenderingDevice.DATA_FORMAT_R32_SFLOAT, storage, inf_bytes)
	_route_dist_a.clear()
	_route_dist_b.clear()
	for route: int in ROUTE_FIELDS:
		_route_dist_a.append(_make_texture(fs, RenderingDevice.DATA_FORMAT_R32_SFLOAT, storage, inf_bytes))
		_route_dist_b.append(_make_texture(fs, RenderingDevice.DATA_FORMAT_R32_SFLOAT, storage, inf_bytes))
	var zero_agents: PackedByteArray = PackedByteArray()
	zero_agents.resize(max_agents * AGENT_BYTES)
	_agents_buf = _rd.storage_buffer_create(zero_agents.size(), zero_agents)
	_damage_buf = _zero_buffer(max_agents * 4)
	_agent_status_buf = _zero_buffer(max_agents * AGENT_STATUS_WORDS * 4)
	_xp_gain_buf = _zero_buffer(max_turrets * 4)
	_blasts_buf = _zero_buffer(32 + BLAST_SLOTS * 32)
	_debris_buf = _zero_buffer(16 + DEBRIS_SLOTS * 32)
	_bullets_buf = _zero_buffer(16 + BULLET_SLOTS * BULLET_BYTES)
	_variants_buf = _zero_buffer(VARIANT_HEADER + (VARIANT_SLOTS + STRUCTURE_SLOTS) * VARIANT_BYTES)
	_cave_buf = _zero_buffer(MAX_CAVE_SHAPES * CaveLayout.SHAPE_BYTES)
	_regions_buf = _zero_buffer(_regions_bytes())
	_sites_buf = _zero_buffer(MAX_SURFACE_SITES * SurfaceLayout.SITE_BYTES)
	var biome_table: PackedByteArray = BiomeCatalog.to_bytes()
	_biome_table_buf = _rd.storage_buffer_create(biome_table.size(), biome_table)
	var classic: PackedByteArray = PackedByteArray()
	classic.resize(world_size * world_size)
	classic.fill(BiomeCatalog.CLASSIC)
	_biome_tex = _make_texture(world_size, RenderingDevice.DATA_FORMAT_R8_UINT, storage, classic)
	var bare: PackedByteArray = PackedByteArray()
	bare.resize(world_size * world_size)
	_deco_tex = _make_texture(world_size, RenderingDevice.DATA_FORMAT_R8_UINT, storage, bare)
	var clearable: int = storage | RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT
	_canopy_tex = _make_texture(world_size, RenderingDevice.DATA_FORMAT_R32_UINT, clearable, PackedByteArray())
	_reveal_tex = _make_texture(ceili(world_size / float(CANOPY_REVEAL_CELL)), RenderingDevice.DATA_FORMAT_R8_UINT,
		clearable, PackedByteArray())
	for blank: RID in [_canopy_tex, _reveal_tex]:
		_rd.texture_clear(blank, Color(0, 0, 0, 0), 0, 1, 0, 1)
	# Until the game loads a wave's variants, slots 0-3 hold the plain kinds (the perf scene's
	# auto-respawn uses 0 and 1).
	for kind: int in EnemyCatalog.count():
		_rd.buffer_update(_variants_buf, VARIANT_HEADER + kind * VARIANT_BYTES, VARIANT_BYTES,
			_variant_bytes(EnemyVariant.new(kind), 1.0))
	var bin_total: int = bins_per_side() * bins_per_side()
	_bin_counts_buf = _zero_buffer((bin_total + 1 + BOSS_SLOTS) * 4)
	_bin_items_buf = _zero_buffer(bin_total * bin_cap * 4)
	_turrets_buf = _zero_buffer(max_turrets * TURRET_BYTES)
	_stats_buf = _zero_buffer(_stats_words() * 4)
	var copy_both: int = RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT
	_vis_tex = _make_texture(world_size, RenderingDevice.DATA_FORMAT_R32_UINT, storage | copy_both, PackedByteArray())
	_vis_build_tex = _make_texture(world_size, RenderingDevice.DATA_FORMAT_R32_UINT, storage | copy_both,
		PackedByteArray())
	_sight_tex = _make_texture(world_size, RenderingDevice.DATA_FORMAT_R32_UINT, storage | copy_both,
		PackedByteArray())
	_memory_tex = _make_texture(world_size, RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM,
		storage | copy_both | RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT, PackedByteArray())
	_occupancy_tex = _make_texture(world_size, RenderingDevice.DATA_FORMAT_R32_UINT, storage | copy_both,
		PackedByteArray())
	# Made without data, these hold whatever the GPU memory last held (a freed world's buildings
	# and sight, in tests running one game after another): clear them once. The occupancy image
	# is otherwise only restamped when a building changes, so the horde saw phantom buildings.
	for blank: RID in [_vis_tex, _vis_build_tex, _sight_tex, _memory_tex, _occupancy_tex]:
		_rd.texture_clear(blank, Color(0, 0, 0, 0), 0, 1, 0, 1)
	_building_damage_buf = _zero_buffer(max_turrets * 4)
	_paints_buf = _zero_buffer(MAX_PAINTS * 8)
	_status_buf = _zero_buffer(max_turrets * 8)
	_report_buf = _zero_buffer(max_turrets * REPORT_BYTES)

	var generate_shader: RID = _make_shader(SHADER_GENERATE)
	var step_shader: RID = _make_shader(SHADER_STEP)
	var render_shader: RID = _make_shader(SHADER_RENDER)
	var cost_shader: RID = _make_shader(SHADER_COST)
	var relax_shader: RID = _make_shader(SHADER_RELAX)
	var agents_shader: RID = _make_shader(SHADER_AGENTS)
	var paint_shader: RID = _make_shader(SHADER_PAINT)
	var mark_shader: RID = _make_shader(SHADER_MARK)
	var turret_init_shader: RID = _make_shader(SHADER_TURRET_INIT)
	var turrets_shader: RID = _make_shader(SHADER_TURRETS)
	var collect_shader: RID = _make_shader(SHADER_COLLECT)
	var extract_shader: RID = _make_shader(SHADER_EXTRACT)
	var fog_shader: RID = _make_shader(SHADER_FOG)
	_p_generate = _rd.compute_pipeline_create(generate_shader)
	_p_step = _rd.compute_pipeline_create(step_shader)
	_p_render = _rd.compute_pipeline_create(render_shader)
	_p_cost = _rd.compute_pipeline_create(cost_shader)
	_p_relax = _rd.compute_pipeline_create(relax_shader)
	_p_agents = _rd.compute_pipeline_create(agents_shader)
	_p_paint = _rd.compute_pipeline_create(paint_shader)
	_p_mark = _rd.compute_pipeline_create(mark_shader)
	_p_turret_init = _rd.compute_pipeline_create(turret_init_shader)
	_p_turrets = _rd.compute_pipeline_create(turrets_shader)
	_p_collect = _rd.compute_pipeline_create(collect_shader)
	_p_extract = _rd.compute_pipeline_create(extract_shader)
	_p_fog = _rd.compute_pipeline_create(fog_shader)
	var debris_shader: RID = _make_shader(SHADER_DEBRIS)
	_p_debris = _rd.compute_pipeline_create(debris_shader)
	_set_debris = _make_set(debris_shader, [_image(0, _world_tex), _image(2, _color_tex), _buffer(14, _debris_buf)])
	var occupancy_shader: RID = _make_shader(SHADER_OCCUPANCY)
	_p_occupancy = _rd.compute_pipeline_create(occupancy_shader)
	_set_occupancy = _make_set(occupancy_shader, [_buffer(7, _turrets_buf), _image(10, _occupancy_tex)])
	var light_shader: RID = _make_shader(SHADER_LIGHT)
	_p_light = _rd.compute_pipeline_create(light_shader)
	_set_light = _make_set(light_shader, [_image(0, _world_tex), _image(1, _height_tex), _image(2, _color_tex),
		_image(3, _lit_tex), _image(4, _light_map_a)])
	var canopy_shader: RID = _make_shader(SHADER_CANOPY)
	_p_canopy = _rd.compute_pipeline_create(canopy_shader)
	_set_canopy = _make_set(canopy_shader, [_image(0, _world_tex), _image(1, _color_tex), _image(2, _canopy_tex),
		_image(3, _reveal_tex), _image(4, _vis_tex), _image(5, _memory_tex), _image(6, _biome_tex),
		_buffer(7, _biome_table_buf)])
	var light_map_shader: RID = _make_shader(SHADER_LIGHT_MAP)
	_p_light_map = _rd.compute_pipeline_create(light_map_shader)
	_set_light_map = _make_set(light_map_shader, [_image(0, _world_tex), _image(1, _color_tex),
		_image(2, _light_map_a), _image(3, _light_map_b)])

	_set_generate = _make_set(generate_shader, [_image(0, _world_tex), _image(1, _height_tex), _buffer(2, _cave_buf),
		_buffer(3, _regions_buf), _buffer(4, _sites_buf), _buffer(5, _biome_table_buf), _image(6, _biome_tex),
		_image(7, _deco_tex)])
	_set_step = _make_set(step_shader, [_image(0, _world_tex), _image(1, _height_tex), _buffer(2, _stats_buf),
		_image(3, _deco_tex)])
	_set_paint = _make_set(paint_shader, [_image(0, _world_tex), _buffer(1, _paints_buf)])
	_set_mark = _make_set(mark_shader, [_image(0, _world_tex)])
	_set_render = _make_set(render_shader, [_image(0, _world_tex), _image(1, _dist_a), _image(2, _color_tex),
		_image(3, _height_tex), _image(4, _vis_tex), _image(5, _memory_tex), _image(6, _biome_tex),
		_buffer(7, _biome_table_buf), _image(8, _deco_tex)])
	_set_cost = _make_set(cost_shader, [_image(0, _world_tex), _image(1, _cost_tex), _image(2, _height_tex),
		_image(3, _occupancy_tex), _image(4, _sap_cost_tex), _image(5, _fly_cost_tex), _image(6, _dig_cost_tex)])
	_set_relax_ab = _make_set(relax_shader, [_image(0, _cost_tex), _image(1, _dist_a), _image(2, _dist_b)])
	_set_relax_ba = _make_set(relax_shader, [_image(0, _cost_tex), _image(1, _dist_b), _image(2, _dist_a)])
	_set_sap_relax_ab = _make_set(relax_shader, [_image(0, _sap_cost_tex), _image(1, _sap_dist_a), _image(2, _sap_dist_b)])
	_set_sap_relax_ba = _make_set(relax_shader, [_image(0, _sap_cost_tex), _image(1, _sap_dist_b), _image(2, _sap_dist_a)])
	_set_fly_relax_ab = _make_set(relax_shader, [_image(0, _fly_cost_tex), _image(1, _fly_dist_a), _image(2, _fly_dist_b)])
	_set_fly_relax_ba = _make_set(relax_shader, [_image(0, _fly_cost_tex), _image(1, _fly_dist_b), _image(2, _fly_dist_a)])
	_set_dig_relax_ab = _make_set(relax_shader, [_image(0, _dig_cost_tex), _image(1, _dig_dist_a), _image(2, _dig_dist_b)])
	_set_dig_relax_ba = _make_set(relax_shader, [_image(0, _dig_cost_tex), _image(1, _dig_dist_b), _image(2, _dig_dist_a)])
	_set_route_relax_ab.clear()
	_set_route_relax_ba.clear()
	for route: int in ROUTE_FIELDS:
		_set_route_relax_ab.append(_make_set(relax_shader, [_image(0, _cost_tex), _image(1, _route_dist_a[route]),
			_image(2, _route_dist_b[route])]))
		_set_route_relax_ba.append(_make_set(relax_shader, [_image(0, _cost_tex), _image(1, _route_dist_b[route]),
			_image(2, _route_dist_a[route])]))
	_set_agents = _make_set(agents_shader, [
		_image(0, _world_tex), _image(1, _dist_a), _image(2, _color_tex), _buffer(3, _agents_buf),
		_buffer(4, _damage_buf), _buffer(5, _bin_counts_buf), _buffer(6, _bin_items_buf),
		_buffer(8, _stats_buf), _image(7, _height_tex), _image(9, _vis_tex),
		_buffer(11, _xp_gain_buf), _buffer(13, _blasts_buf),
		_buffer(14, _debris_buf), _buffer(15, _variants_buf),
		_buffer(16, _turrets_buf), _image(10, _occupancy_tex), _buffer(12, _building_damage_buf), _buffer(17, _status_buf),
		_image(18, _sap_dist_a), _image(19, _fly_dist_a), _image(20, _route_dist_a[0]), _image(21, _route_dist_a[1]),
		_image(22, _memory_tex),
		_buffer(23, _agent_status_buf)])
	_set_collect = _make_set(collect_shader, [_image(0, _world_tex), _buffer(8, _stats_buf)])
	var masks_shader: RID = _make_shader(SHADER_MASKS)
	_p_masks = _rd.compute_pipeline_create(masks_shader)
	_masks_buf = _zero_buffer(world_size * world_size) # One byte per pixel.
	_set_masks = _make_set(masks_shader, [_image(0, _world_tex), _buffer(1, _masks_buf), _image(2, _deco_tex),
		_image(3, _memory_tex)])
	var probe_shader: RID = _make_shader(SHADER_PROBE)
	_p_probe = _rd.compute_pipeline_create(probe_shader)
	var probe_words: PackedInt32Array = PackedInt32Array()
	probe_words.resize(ProbeResult.WORDS)
	probe_words[0] = -1 # All ones: no enemy found yet.
	var probe_bytes: PackedByteArray = probe_words.to_byte_array()
	_probe_buf = _rd.storage_buffer_create(probe_bytes.size(), probe_bytes)
	_set_extract = _make_set(extract_shader, [_image(0, _world_tex), _buffer(7, _turrets_buf), _buffer(17, _status_buf),
		_buffer(8, _stats_buf)])
	_set_turret_init = _make_set(turret_init_shader, [_buffer(7, _turrets_buf)])
	# The horde's buffers first: turrets and bullets hit it (horde_hit.glslinc).
	_horde_buffers = HordeLayer.new()
	_horde_buffers.make_buffers(_rd, world_size if pixel_horde else 0)
	_set_probe = _make_set(probe_shader, [_buffer(0, _agents_buf), _image(1, _world_tex), _image(2, _vis_tex),
		_buffer(3, _probe_buf), _buffer(4, _variants_buf), _buffer(5, _agent_status_buf),
		_buffer(6, _horde_buffers.cells_rid()), _buffer(7, _horde_buffers.status_rid()),
		_buffer(8, _turrets_buf), _image(9, _height_tex), _image(10, _memory_tex)])
	var horde_hit: Array[RDUniform] = [_buffer(25, _horde_buffers.cells_rid()), _buffer(26, _horde_buffers.damage_rid()),
		_buffer(27, _horde_buffers.kinds_rid()), _buffer(28, _horde_buffers.bins_rid()),
		_buffer(29, _horde_buffers.status_rid())]
	var pockets_shader: RID = _make_shader(SHADER_POCKETS)
	_p_pockets = _rd.compute_pipeline_create(pockets_shader)
	_set_pockets = _make_set(pockets_shader, [_image(0, _world_tex), _image(1, _deco_tex), _image(2, _occupancy_tex),
		_buffer(3, _horde_buffers.cells_rid())])
	_set_turrets = _make_set(turrets_shader, _joined(horde_hit, [
		_image(0, _world_tex), _image(2, _color_tex), _buffer(3, _agents_buf), _buffer(4, _damage_buf),
		_buffer(5, _bin_counts_buf), _buffer(6, _bin_items_buf), _buffer(7, _turrets_buf), _image(8, _height_tex),
		_image(9, _vis_tex), _buffer(11, _xp_gain_buf), _buffer(13, _blasts_buf), _buffer(15, _variants_buf),
		_buffer(12, _building_damage_buf), _buffer(17, _status_buf), _buffer(10, _report_buf), _buffer(22, _stats_buf), _buffer(23, _agent_status_buf),
		_buffer(24, _bullets_buf)]))
	var bullets_shader: RID = _make_shader(SHADER_BULLETS)
	_p_bullets = _rd.compute_pipeline_create(bullets_shader)
	_set_bullets = _make_set(bullets_shader, _joined(horde_hit, [
		_image(0, _world_tex), _image(2, _color_tex), _buffer(3, _agents_buf), _buffer(4, _damage_buf),
		_buffer(5, _bin_counts_buf), _buffer(6, _bin_items_buf), _buffer(11, _xp_gain_buf), _buffer(15, _variants_buf),
		_buffer(22, _stats_buf), _buffer(23, _agent_status_buf), _buffer(24, _bullets_buf)]))
	_set_fog = _make_set(fog_shader, [_image(0, _height_tex), _buffer(1, _turrets_buf), _image(2, _vis_build_tex),
		_image(3, _world_tex)])
	if pixel_horde:
		_horde = _horde_buffers
		_horde.init(_world_tex, _dist_a, _color_tex, _height_tex, _vis_tex, _occupancy_tex,
			_turrets_buf, _building_damage_buf, _stats_buf, _blasts_buf, _xp_gain_buf, _status_buf, _dig_dist_a,
			_fly_dist_a)
		# Every kind at wave HP scale 1 until a wave loads its own (set_variants).
		for kind: int in HordeLayer.KINDS_USED:
			_horde.set_kind(kind, HordeLayer.kind_bytes(_horde_variant(kind), 1.0))


# Reads the world and heights back (render thread) and writes the map file.
func _save_map(path: String, meta: Dictionary) -> void:
	var ok: bool = false
	if _rd != null and _world_tex.is_valid():
		var world: PackedByteArray = _rd.texture_get_data(_world_tex, 0)
		var heights: PackedByteArray = _rd.texture_get_data(_height_tex, 0)
		var biome: PackedByteArray = _rd.texture_get_data(_biome_tex, 0)
		var deco: PackedByteArray = _rd.texture_get_data(_deco_tex, 0)
		ok = MapFile.write(path, meta, world, heights, biome, deco) == OK
	map_saved.emit.call_deferred(path, ok)


func _gpu_frame(tick: TickInput) -> void:
	if _rd == null or not _p_collect.is_valid():
		return
	_frame += 1
	var ws: int = world_size
	var fs: int = flow_size()
	var world_groups: int = ceili(ws / 8.0)
	var bins: int = bins_per_side()

	_rd.capture_timestamp(TIMESTAMP_START)
	_rd.buffer_clear(_bin_counts_buf, 0, (bins * bins + 1 + BOSS_SLOTS) * 4)
	# The rock cells add up between reads (rock_broken) and are cleared after each one.
	_rd.buffer_clear(_stats_buf, 0, (_stats_words() if _rock_read_sent else _rock_start()) * 4)
	_rock_read_sent = false
	for run: RecordRun in tick.record_runs:
		_rd.buffer_update(_turrets_buf, run.slot * TURRET_BYTES, run.bytes.size(), run.bytes)
	# Changes to buildings that got no new record this tick go in one by one.
	for slot: int in tick.element_writes:
		var element_bytes: PackedByteArray = PackedByteArray()
		element_bytes.resize(4)
		element_bytes.encode_u32(0, tick.element_writes[slot])
		_rd.buffer_update(_turrets_buf, slot * TURRET_BYTES + ELEMENT_OFFSET, 4, element_bytes)
	for write: Vector3 in tick.status_writes:
		var status_bytes: PackedByteArray = PackedByteArray()
		status_bytes.resize(4)
		status_bytes.encode_u32(0, ceili(write.z * Engine.physics_ticks_per_second))
		_rd.buffer_update(_agent_status_buf, (int(write.x) * AGENT_STATUS_WORDS + int(write.y)) * 4, 4, status_bytes)
	# Deliveries go in the ammo_add/ore_add fields; the turrets pass adds them this tick and
	# zeroes them.
	for slot: int in tick.ammo_adds:
		var add_bytes: PackedByteArray = PackedByteArray()
		add_bytes.resize(8)
		add_bytes.encode_float(0, tick.ammo_adds[slot].x)
		add_bytes.encode_float(4, tick.ammo_adds[slot].y)
		_rd.buffer_update(_turrets_buf, slot * TURRET_BYTES + ADDS_OFFSET, 8, add_bytes)
	for slot: int in tick.element_adds:
		var charge_bytes: PackedByteArray = PackedByteArray()
		charge_bytes.resize(4)
		charge_bytes.encode_float(0, tick.element_adds[slot])
		_rd.buffer_update(_turrets_buf, slot * TURRET_BYTES + ELEMENT_ADD_OFFSET, 4, charge_bytes)
	# Repairs go into the building damage buffer as negative bites (the turrets pass zeroed it
	# last tick); the turrets pass takes them off the wear this tick.
	for slot: int in tick.repairs:
		var repair_bytes: PackedByteArray = PackedByteArray()
		repair_bytes.resize(4)
		repair_bytes.encode_s32(0, -roundi(tick.repairs[slot] * 1000.0))
		_rd.buffer_update(_building_damage_buf, slot * 4, 4, repair_bytes)
	if not tick.paints.is_empty():
		var centers: PackedInt32Array = PackedInt32Array()
		for batch: PaintBatch in tick.paints:
			centers.append_array(batch.centers)
		_rd.buffer_update(_paints_buf, 0, centers.size() * 4, centers.to_byte_array())
	if tick.clear_bullets:
		_rd.buffer_clear(_bullets_buf, 0, 16 + BULLET_SLOTS * BULLET_BYTES)
	if tick.occupancy_dirty:
		_rd.texture_clear(_occupancy_tex, Color(0, 0, 0, 0), 0, 1, 0, 1)
	for slot: int in tick.structure_writes:
		_rd.buffer_update(_agents_buf, slot * AGENT_BYTES, AGENT_BYTES, tick.structure_writes[slot])
	if not tick.cave_bytes.is_empty():
		_rd.buffer_update(_cave_buf, 0, tick.cave_bytes.size(), tick.cave_bytes)
	if not tick.region_bytes.is_empty():
		_rd.buffer_update(_regions_buf, 0, mini(tick.region_bytes.size(), _regions_bytes()), tick.region_bytes)
	if not tick.site_bytes.is_empty():
		_rd.buffer_update(_sites_buf, 0, tick.site_bytes.size(), tick.site_bytes)
	for slot: int in tick.variant_uploads:
		_rd.buffer_update(_variants_buf, VARIANT_HEADER + slot * VARIANT_BYTES, VARIANT_BYTES, tick.variant_uploads[slot])
	if _horde != null:
		if tick.regenerate or tick.kill_all or tick.world_load.size() == 4:
			_horde.clear()
		_horde.clear_stats(not tick.view_only)
		for kind: int in tick.horde_kinds:
			_horde.set_kind(kind, tick.horde_kinds[kind])
	if tick.kill_all:
		# Every enemy but the nests.
		var keep: int = _structure_slots() * AGENT_BYTES
		_rd.buffer_clear(_agents_buf, keep, max_agents * AGENT_BYTES - keep)
	if tick.world_load.size() == 4:
		_rd.texture_update(_world_tex, 0, tick.world_load[0])
		_rd.texture_update(_height_tex, 0, tick.world_load[1])
		_rd.texture_update(_biome_tex, 0, tick.world_load[2])
		_rd.texture_update(_deco_tex, 0, tick.world_load[3])
	if not tick.height_load.is_empty():
		_rd.texture_update(_height_tex, 0, tick.height_load)
	var spawn_bytes: PackedByteArray = tick.spawn_budget.to_byte_array()
	_rd.buffer_update(_variants_buf, 0, spawn_bytes.size(), spawn_bytes)
	_update_fog_textures(tick)
	var list: int = _rd.compute_list_begin()
	var block_groups: int = ceili(ws / 16.0)
	if tick.regenerate:
		var t: TerrainSettings = terrain
		_dispatch(list, _p_generate, _set_generate,
			_push([ws, ws, world_seed, noise_scale, core_radius, clear_radius, t.hill_scale, t.hill_height,
				t.cliff_amount, t.canyon_amount, t.water_level, t.plateau_height, t.dig_limit, t.ore_richness, t.cocoon_size, t.tunnel_count, t.tunnel_width,
				floori(tick.cave_bytes.size() / float(CaveLayout.SHAPE_BYTES)), t.bedrock_border,
				t.soft_dirt, t.hard_rock, t.hardness_depth,
				surface_layout.region_size if surface_layout != null else 0.0,
				surface_layout.side if surface_layout != null and not tick.region_bytes.is_empty() else 0,
				floori(tick.site_bytes.size() / float(SurfaceLayout.SITE_BYTES)), t.border_warp, 0, 0]),
			world_groups, world_groups)
		# Let liquids and gases settle so the map starts at rest.
		for pass_index: int in t.settle_passes:
			_dispatch(list, _p_step, _set_step, _push([ws, ws, pass_index % 2, pass_index % 2, pass_index, 0.0]),
				block_groups, block_groups)
	for op: MarkOp in tick.mark_ops:
		_dispatch(list, _p_mark, _set_mark,
			_push([ws, ws, op.cells.position.x, op.cells.position.y, op.cells.size.x, op.cells.size.y, int(op.on), 0]),
			ceili(op.cells.size.x / 8.0), ceili(op.cells.size.y / 8.0))
	var first_stroke: int = 0
	for batch: PaintBatch in tick.paints:
		var side: int = ceili((batch.radius * 2 + 1) / 8.0)
		_dispatch(list, _p_paint, _set_paint,
			_push([ws, ws, first_stroke, batch.radius, batch.material, _frame, 0, 0]), side, side, batch.count())
		first_stroke += batch.count()
	# Tree crowns follow the trunks: rebuilt after the map is made, loaded or painted.
	if tick.regenerate or tick.world_load.size() == 4 or not tick.paints.is_empty():
		_dispatch(list, _p_canopy, _set_canopy, _canopy_push(tick, CANOPY_BUILD), world_groups, world_groups)
	# Cracks round dens placed or woken this tick (after the generator, which clears the deco).
	for hint: Vector3 in tick.den_hints:
		var reach: int = ceili(DEN_HINT_RADIUS) + 1
		var groups: int = ceili((reach * 2 + 1) / 8.0)
		_dispatch(list, _p_pockets, _set_pockets, _push([ws, ws, POCKETS_DEN, _frame, floori(hint.x) - reach,
			floori(hint.y) - reach, hint.x, hint.y, DEN_HINT_RADIUS, int(hint.z), 0, 0]), groups, groups)
	for stamp: PocketStamp in tick.pocket_stamps:
		var reach: int = ceili(stamp.radius) + 1
		var groups: int = ceili((reach * 2 + 1) / 8.0)
		_dispatch(list, _p_pockets, _set_pockets, _push([ws, ws, stamp.mode, _frame, floori(stamp.at.x) - reach,
			floori(stamp.at.y) - reach, stamp.at.x, stamp.at.y, stamp.radius, stamp.deco, 0, 0]), groups, groups)
	if tick.occupancy_dirty and tick.turrets > 0:
		_dispatch(list, _p_occupancy, _set_occupancy, _push([ws, ws, tick.turrets, 0]),
			_slot_groups(tick.turrets).x, _slot_groups(tick.turrets).y)
	if tick.regenerate or not tick.world_load.is_empty():
		_settle_flow(list)
	_dispatch_sim(list, tick)
	# Colors, then agents (which also fill the spatial grid), then turrets on top. While
	# paused (view only) agents and turrets are only drawn.
	_dispatch(list, _p_render, _set_render, _push([ws, ws, cell_px, int(tick.flow_view), _frame, collect_radius,
		terrain.hill_height, int(show_contours), tick.preview.x, tick.preview.y, tick.preview.z, int(tick.preview.w),
		int(lighting), int(hide_unexplored), tick.time, 0,
		core_color.r, core_color.g, core_color.b, 0.0]),
		world_groups, world_groups)
	# The pixel horde moves and is drawn over the ground, under agents, turrets and bullets.
	if _horde != null and tick.horde:
		if time_passes:
			list = _split_list(list, TIMESTAMP_HORDE)
		_horde.record(list, tick.horde_settings, fs, cell_px, _frame, tick.dt, _buildings_block(), tick.horde_spawns,
			not tick.view_only)
		if time_passes:
			list = _split_list(list, TIMESTAMP_HORDE_END)
	if tick.agents > 0:
		_dispatch(list, _p_agents, _set_agents,
			_push([ws, ws, fs, fs, cell_px, tick.agents, _frame, tick.dt, bins, bin_px, bin_cap,
				int(_buildings_block()), tick.nest_angle, agent_speed_scale, int(auto_respawn), core_radius, int(tick.view_only),
				tick.spawn_mode, tick.spawn_at.x, tick.spawn_at.y,
				world_seed, -1.0 if terrain.caves else terrain.cocoon_size, _site_nests, terrain.tunnel_width,
				tick.nest_place, salvage_scale, ore_drop_scale, _structure_slots() | (tick.routes << 16) | (int(hide_unexplored) << 24)] + _sites_push()),
			ceili(tick.agents / 256.0), 1)
	# Flying debris moves and lands (only drawn while paused), drawn over the agents.
	_dispatch(list, _p_debris, _set_debris, _push([ws, ws, _frame, tick.dt, int(tick.view_only), 0, 0, 0]),
		ceili(DEBRIS_SLOTS / 64.0), 1)
	if use_turret_spiral and tick.reset_turrets and tick.turrets > 0:
		var spacing: float = minf(6.0, ws * 0.48 / sqrt(tick.turrets + 30.0))
		_dispatch(list, _p_turret_init, _set_turret_init, _push([ws, ws, tick.turrets, world_seed, spacing, spiral_kind]),
			ceili(tick.turrets / 256.0), 1)
	if time_passes:
		list = _split_list(list, TIMESTAMP_TURRETS)
	if tick.turrets > 0:
		_dispatch(list, _p_turrets, _set_turrets, _push([ws, ws, bins, bin_px, bin_cap, tick.turrets, _frame, tick.dt,
			int(line_of_sight), int(tick.view_only), hazard_scale, magazine_scale] + turret_damage_scale + turret_rate_scale + turret_range_scale + [int(not use_turret_spiral) | (2 if tick.bullets else 0) | (4 if tick.horde else 0)]),
			ceili(tick.turrets / 64.0), 1)
	if time_passes:
		list = _split_list(list, TIMESTAMP_BULLETS)
	# Bullets fly after the turrets fired this tick's, and are drawn before the picture is lit.
	if tick.bullets:
		_dispatch(list, _p_bullets, _set_bullets, _push([ws, ws, bins, bin_px, bin_cap, _frame, tick.dt, int(tick.view_only), int(tick.horde)]),
			ceili(BULLET_SLOTS / 64.0), 1)
	# Hazard pockets burst under buildings, fire and the horde (surface world).
	if tick.pockets:
		_dispatch(list, _p_pockets, _set_pockets, _push([ws, ws, POCKETS_BURST, _frame, 0, 0, 0.0, 0.0, 0.0, 0, int(pixel_horde), 0]),
			world_groups, world_groups)
	# Tree crowns over everything drawn so far, see-through round enemies and buildings.
	if time_passes:
		list = _split_list(list, TIMESTAMP_CANOPY)
	if tick.canopies:
		var reveal_groups: int = ceili(ceili(ws / float(CANOPY_REVEAL_CELL)) / 8.0)
		_dispatch(list, _p_canopy, _set_canopy, _canopy_push(tick, CANOPY_REVEAL), reveal_groups, reveal_groups)
		_dispatch(list, _p_canopy, _set_canopy, _canopy_push(tick, CANOPY_DRAW), world_groups, world_groups)
	if time_passes:
		list = _split_list(list, TIMESTAMP_LIGHT)
	# Light the finished picture (or copy it through when lighting is off). First the light map:
	# gather what glows, blur it across, then down.
	var map_size: int = ceili(ws / float(LIGHT_MAP_CELL))
	var map_groups: int = ceili(map_size / 8.0)
	if lighting:
		for mode: int in 3:
			_dispatch(list, _p_light_map, _set_light_map, _push([ws, ws, map_size, map_size, mode, 0, 0, 0]),
				map_groups, map_groups)
	var fire_strength: float = fire_light * lerpf(fire_light_by_day, 1.0, night_share)
	var core_glow: Color = core_color.lerp(Color.WHITE, 0.3)
	var dir: Vector3 = light_direction
	_dispatch(list, _p_light, _set_light, _push([ws, ws, _frame, int(lighting),
		dir.x, dir.y, dir.z, terrain_shading if terrain_depth else 0.0,
		light_color.r, light_color.g, light_color.b, light_color.a,
		ambient_light.r, ambient_light.g, ambient_light.b, valley_shade if terrain_depth else 0.0,
		light_relief, rock_height, shadow_strength, occlusion_strength,
		building_glow.r, building_glow.g, building_glow.b, building_glow.a,
		fire_strength, float(LIGHT_MAP_CELL), tick.time, cloud_shadows,
		core_glow.r, core_glow.g, core_glow.b, hill_shadow_reach if terrain_depth else 0.0]), world_groups, world_groups)
	if time_passes:
		list = _split_list(list, TIMESTAMP_LIGHT_END)
	if not tick.view_only:
		# Transmitters pick up after the turrets pass has applied this tick's deliveries (the perf
		# spiral has none).
		if not use_turret_spiral and tick.turrets > 0:
			_dispatch(list, _p_extract, _set_extract, _push([ws, ws, tick.turrets, siphon_rate * pickup_speed_scale / Engine.physics_ticks_per_second, _frame,
				store_scale, link_range, 0]), _slot_groups(tick.turrets).x, _slot_groups(tick.turrets).y)
		if collect_radius > 0.0:
			_dispatch(list, _p_collect, _set_collect, _push([ws, ws, collect_radius, collect_rate, _frame]),
				world_groups, world_groups)
	if _masks_due:
		_dispatch(list, _p_masks, _set_masks, _push([ws, ws, 0, 0]), ceili(ws / 4.0 / 8.0), world_groups)
	if tick.probe:
		# Also while paused: the player looks at enemies and ground with the game stopped.
		# Stage 2 (turrets that could dig the cell) first: stage 1 writes its answer out.
		var probe_groups: Dictionary[int, int] = {2: ceili(tick.turrets / 256.0), 0: ceili(tick.agents / 256.0), 1: 1}
		for stage: int in probe_groups:
			if probe_groups[stage] == 0:
				continue
			_dispatch(list, _p_probe, _set_probe, _push([ws, ws, tick.probe_at.x, tick.probe_at.y, probe_reach,
				tick.agents, _structure_slots(), stage, tick.probe_follow, int(pixel_horde), tick.turrets] + turret_range_scale),
				probe_groups[stage], 1)
	_rd.compute_list_end()
	_rd.capture_timestamp(TIMESTAMP_END)
	if _masks_due:
		_masks_due = false
		_rd.buffer_get_data_async(_masks_buf, _on_masks_read)
	if tick.read_flow:
		_rd.texture_get_data_async(_dist_a, 0, _on_flow_read)
	if tick.probe:
		_rd.buffer_get_data_async(_probe_buf, _on_probe_read.bind(tick.probe_at, tick.probe_follow))
	if tick.view_only:
		return
	if _horde != null and tick.horde:
		_horde.read_stats(_on_horde_read)
	# Read the counters back without stalling: the callback runs once the GPU is done.
	_rock_read_sent = _frame % ROCK_READ_TICKS == 0
	_rd.buffer_get_data_async(_stats_buf, _on_stats_read.bind(_rock_read_sent), 0,
		(_stats_words() if _rock_read_sent else _rock_start()) * 4)
	if tick.read_ammo and tick.turrets > 0:
		_rd.buffer_get_data_async(_report_buf, _on_ammo_read.bind(tick.id), 0, tick.turrets * REPORT_BYTES)


# canopy.glsl's push constants for [param mode] (its Params block: 12 values).
func _canopy_push(tick: TickInput, mode: int) -> PackedByteArray:
	return _push([world_size, world_size, mode, _frame, tick.cursor.x, tick.cursor.y, tick.cursor.z,
		int(int(tick.preview.w) != 0), int(hide_unexplored), tick.time, int(lighting), 0])


# A new map's ground distance field, relaxed until it has crossed the whole map: FrontDirector
# finds the fronts with it before the first tick, also while the game starts paused.
func _settle_flow(list: int) -> void:
	var fs: int = flow_size()
	var groups: int = ceili(fs / 8.0)
	_dispatch(list, _p_cost, _set_cost, _push([fs, fs, world_size, world_size, cell_px, int(_buildings_block())]),
		groups, groups)
	for i: int in fs * SETTLE_FLOW_PASSES: # Even, so the result lands in _dist_a.
		_dispatch(list, _p_relax, _set_relax_ab if i % 2 == 0 else _set_relax_ba, _push([fs, fs]), groups, groups)


# The simulation passes of a tick: material sim and flow field (skipped while paused), and
# fog (kept running while paused, so a new map's first picture shows).
func _dispatch_sim(list: int, tick: TickInput) -> void:
	var ws: int = world_size
	var fs: int = flow_size()
	var flow_groups: int = ceili(fs / 8.0)
	var block_groups: int = ceili(ws / 16.0)
	if not tick.view_only:
		# Material sim: two Margolus passes with alternating block offsets.
		for pass_index: int in 2:
			var offset: int = (_frame * 2 + pass_index) % 2
			_dispatch(list, _p_step, _set_step,
				_push([ws, ws, offset, offset, _frame * 2 + pass_index, dig_rate]), block_groups, block_groups)
		# Flow field.
		_dispatch(list, _p_cost, _set_cost, _push([fs, fs, ws, ws, cell_px, int(_buildings_block())]), flow_groups,
			flow_groups)
		for i: int in relax_iterations:
			var relax_set: RID = _set_relax_ab if i % 2 == 0 else _set_relax_ba
			_dispatch(list, _p_relax, relax_set, _push([fs, fs]), flow_groups, flow_groups)
			if _buildings_block(): # Sappers' field (buildings as goals); the perf scene has none.
				relax_set = _set_sap_relax_ab if i % 2 == 0 else _set_sap_relax_ba
				_dispatch(list, _p_relax, relax_set, _push([fs, fs]), flow_groups, flow_groups)
				relax_set = _set_fly_relax_ab if i % 2 == 0 else _set_fly_relax_ba # Flyers' field.
				_dispatch(list, _p_relax, relax_set, _push([fs, fs]), flow_groups, flow_groups)
			if pixel_horde: # The horde's diggers' field.
				relax_set = _set_dig_relax_ab if i % 2 == 0 else _set_dig_relax_ba
				_dispatch(list, _p_relax, relax_set, _push([fs, fs]), flow_groups, flow_groups)
			for route: int in tick.routes: # Alternate routes for big waves.
				relax_set = _set_route_relax_ab[route] if i % 2 == 0 else _set_route_relax_ba[route]
				_dispatch(list, _p_relax, relax_set, _push([fs, fs, tick.route_seed + route * 7717, route_warp]),
					flow_groups, flow_groups)
	# Fog: this tick's share of the viewers casts its rays into the visibility being built.
	# On a new map every viewer goes at once, so the first picture shows on the next tick.
	if tick.sight:
		# A new map casts every viewer at once, as many rounds as the dispatch's row limit needs.
		var rounds: int = ceili((tick.turrets + 1) / float(MAX_GROUPS)) if tick.regenerate else fog_rounds
		var phase: int = 0 if tick.regenerate else _fog_phase
		var viewer_rows: int = ceili((tick.turrets + 1 - phase) / float(rounds))
		var rays: int = mini(1024, ceili(TAU * maxf(core_sight, MAX_TURRET_SIGHT) * sight_scale * 1.4))
		if viewer_rows > 0:
			_dispatch(list, _p_fog, _set_fog, _push([ws, ws, tick.turrets, rounds, phase, rays,
				ws * 0.5, ws * 0.5, core_sight, core_eye, sight_scale, eye_bonus]), ceili(rays / 64.0), viewer_rows)
		_fog_phase = 0 if tick.regenerate else (_fog_phase + 1) % fog_rounds


# Texture copies and clears can't run inside a compute list, so the fog bookkeeping happens
# before it: forget everything on a new map, swap in a finished visibility picture, or fill
# visibility with "all visible" while fog is off.
func _update_fog_textures(tick: TickInput) -> void:
	var size: Vector3 = Vector3(world_size, world_size, 1)
	_masks_countdown -= 1
	if _masks_countdown <= 0 and not tick.regenerate:
		_masks_countdown = MASKS_READ_TICKS
		_masks_due = true
	if tick.regenerate:
		_rd.texture_clear(_memory_tex, Color(0, 0, 0, 0), 0, 1, 0, 1)
		_rd.texture_clear(_vis_tex, Color(0, 0, 0, 0), 0, 1, 0, 1)
		_rd.texture_clear(_vis_build_tex, Color(0, 0, 0, 0), 0, 1, 0, 1)
		_fog_phase = 0
		_vis_filled = false
	if not tick.fog:
		if not _vis_filled:
			var all_visible: PackedInt32Array = PackedInt32Array()
			all_visible.resize(world_size * world_size)
			all_visible.fill(VIS_ALL)
			_rd.texture_update(_vis_tex, 0, all_visible.to_byte_array())
			_vis_filled = true
			visibility_read.emit.call_deferred(PackedByteArray())
		if tick.sight and _fog_phase == 0 and not tick.regenerate:
			# The real picture keeps being built for sight_read listeners.
			_rd.texture_copy(_vis_build_tex, _sight_tex, Vector3.ZERO, Vector3.ZERO, size, 0, 0, 0, 0)
			_rd.texture_clear(_vis_build_tex, Color(0, 0, 0, 0), 0, 1, 0, 1)
			_rd.texture_get_data_async(_sight_tex, 0, _on_sight_read)
		return
	if _vis_filled:
		# Fog just came back on: start a fresh picture.
		_rd.texture_clear(_vis_build_tex, Color(0, 0, 0, 0), 0, 1, 0, 1)
		_fog_phase = 0
		_vis_filled = false
	elif _fog_phase == 0 and not tick.regenerate:
		# Every viewer has had its turn: show the new picture and start the next one.
		_rd.texture_copy(_vis_build_tex, _vis_tex, Vector3.ZERO, Vector3.ZERO, size, 0, 0, 0, 0)
		_rd.texture_clear(_vis_build_tex, Color(0, 0, 0, 0), 0, 1, 0, 1)
		# The CPU needs it too (building is only allowed in sight); read without stalling.
		_rd.texture_get_data_async(_vis_tex, 0, _on_visibility_read)


func _on_masks_read(data: PackedByteArray) -> void:
	masks_read.emit.call_deferred(data)


func _on_flow_read(data: PackedByteArray) -> void:
	flow_read.emit.call_deferred(data.to_float32_array())


func _on_probe_read(data: PackedByteArray, at: Vector2, follow: int) -> void:
	var result: ProbeResult = ProbeResult.decode(data, at)
	result.follow_asked = follow
	probe_read.emit.call_deferred(result)


func _on_visibility_read(data: PackedByteArray) -> void:
	visibility_read.emit.call_deferred(data)
	sight_read.emit.call_deferred(data)


func _on_sight_read(data: PackedByteArray) -> void:
	sight_read.emit.call_deferred(data)


# The turrets pass packs the report so each part is one copy, however many buildings there are
# (Report in turrets.glsl).
func _on_ammo_read(data: PackedByteArray, tick_id: int) -> void:
	var count: int = floori(data.size() / float(REPORT_BYTES))
	_finish_ammo_read.call_deferred(data.slice(0, count * 16).to_vector4_array(),
		data.slice(count * 16, count * 20).to_float32_array(),
		data.slice(count * 20, count * 24).to_float32_array(), tick_id)


# Main thread: the read happened after tick [param tick_id], so deliveries and repairs uploaded
# later aren't in it yet; add them so the levels are current.
func _finish_ammo_read(levels: PackedVector4Array, charges: PackedFloat32Array,
		dark: PackedFloat32Array, tick_id: int) -> void:
	var cost_start: int = Time.get_ticks_usec()
	_pending_adds = _pending_adds.filter(func(sent: TickAdds) -> bool: return sent.id > tick_id)
	for sent: TickAdds in _pending_adds:
		for slot: int in sent.ammo:
			if slot < levels.size():
				var adds: Vector2 = sent.ammo[slot]
				levels[slot] += Vector4(adds.x, adds.y, 0.0, 0.0)
		for slot: int in sent.repairs:
			if slot < levels.size():
				levels[slot].w -= sent.repairs[slot]
		for slot: int in sent.charges:
			if slot < charges.size():
				charges[slot] += sent.charges[slot]
	for slot: int in _ammo_adds:
		if slot < levels.size():
			var adds: Vector2 = _ammo_adds[slot]
			levels[slot] += Vector4(adds.x, adds.y, 0.0, 0.0)
	for slot: int in _repairs:
		if slot < levels.size():
			levels[slot].w -= _repairs[slot]
	ammo_read.emit(levels)
	for slot: int in _element_adds:
		if slot < charges.size():
			charges[slot] += _element_adds[slot]
	element_shots_read.emit(charges)
	dark_read.emit(dark)
	FrameCosts.add(&"ammo_read", cost_start)


# Dark seconds left per slot, from the status buffer read after frame [param frame].
func _on_stats_read(data: PackedByteArray, with_rock: bool) -> void:
	if with_rock:
		_read_rock(data)
	_set_alive.call_deferred(data.decode_u32(12))
	_emit_tick_stats.call_deferred(data.decode_u32(0), data.decode_u32(4), data.decode_u32(8), data.decode_u32(12),
		data.decode_u32(20), data.decode_u32(24))
	_read_heat(data)
	var hit: int = data.decode_u32(STAT_STRUCTURES_HIT * 4)
	if hit != 0:
		structures_hit.emit.call_deferred(hit)
	var open: int = data.decode_u32(STAT_STRUCTURES_OPEN * 4)
	if open & STAT_OPEN_WRITTEN:
		_set_open.call_deferred(open & ~STAT_OPEN_WRITTEN)
	var essence: int = data.decode_u32(STAT_ESSENCE * 4)
	if essence > 0:
		essence_collected.emit.call_deferred(essence)
	if open & STAT_OPEN_WRITTEN: # The sim ran, so the alive bits were written.
		_set_boss_slots.call_deferred(data.decode_u32(STAT_BOSS_ALIVE * 4) | (data.decode_u32(STAT_BOSS_ALIVE * 4 + 4) << 32))
	for end: int in mini(data.decode_u32(STAT_BOSS_ENDS * 4), STAT_BOSS_END_MAX):
		var word: int = data.decode_u32((STAT_BOSS_ENDS + 1 + end * 2) * 4)
		boss_ended.emit.call_deferred(word & 0xFF, (word & 0x100) != 0, data.decode_float((STAT_BOSS_ENDS + 2 + end * 2) * 4))
	var destroyed: int = data.decode_u32(28)
	var placed_bits: int = data.decode_u32(32)
	if destroyed == 0 and placed_bits == 0:
		return
	var placed: Dictionary[int, Vector2] = {}
	for slot: int in STRUCTURE_SLOTS:
		if placed_bits & (1 << slot):
			placed[slot] = Vector2(data.decode_float(36 + slot * 8), data.decode_float(40 + slot * 8))
	_on_nests_read.call_deferred(destroyed, placed)


# Main thread: the variant slots with a living boss at the last readback.
func _set_boss_slots(slots: int) -> void:
	boss_slots = slots


## Whether a wave's boss (a boss in the wave slots, not a den's) is alive at the last readback.
func wave_boss_alive() -> bool:
	var wave_bosses: int = ((1 << WAVE_BOSS_SLOTS) - 1) << WAVE_BOSS_BASE
	return boss_slots & (((1 << WAVE_SLOTS) - 1) | wave_bosses) != 0


# Main thread: a tick's counters; "alive" counts the horde's enemies too (the wave director
# waits on it).
func _emit_tick_stats(core_damage: int, kills: int, rubble: int, alive: int, ore: int, acid_ate: int) -> void:
	tick_stats.emit(core_damage, kills, rubble, alive + horde_alive, ore, acid_ate)


# Render thread: the heat cells that saw damage this tick, for enemies_hit.
func _read_heat(data: PackedByteArray) -> void:
	var side: int = _heat_side()
	var heat: Dictionary[Vector2, float] = {}
	var start: int = STATS_COUNT * 4
	for i: int in mini(side * side, (data.size() - start) >> 2):
		var tenths: int = data.decode_u32(start + i * 4)
		if tenths > 0:
			heat[(Vector2(i % side, floori(i / float(side))) + Vector2(0.5, 0.5)) * HEAT_CELL] = tenths / 10.0
	if not heat.is_empty():
		enemies_hit.emit.call_deferred(heat)
	var drops_start: int = start + side * side * 4
	if data.size() < drops_start + side * side * 4 + 4 or data.decode_u32(drops_start + side * side * 4) == 0:
		return # Not a counting tick.
	var drops: Dictionary[Vector2, float] = {}
	for i: int in side * side:
		var units: int = data.decode_u32(drops_start + i * 4)
		if units > 0:
			drops[(Vector2(i % side, floori(i / float(side))) + Vector2(0.5, 0.5)) * HEAT_CELL] = units
	drops_seen.emit.call_deferred(drops)


# Render thread: the rock broken per HEAT_CELL cell since the last read, for rock_broken.
func _read_rock(data: PackedByteArray) -> void:
	var side: int = _heat_side()
	var start: int = _rock_start() * 4
	if data.size() < start + side * side * 4:
		return
	var cells: PackedInt32Array = data.slice(start, start + side * side * 4).to_int32_array()
	var broken: Dictionary[Vector2, float] = {}
	for i: int in cells.size():
		if cells[i] > 0:
			broken[(Vector2(i % side, floori(i / float(side))) + Vector2(0.5, 0.5)) * HEAT_CELL] = cells[i]
	if not broken.is_empty():
		rock_broken.emit.call_deferred(broken)


# Main thread: the structures with a path to the core, told when they change.
func _set_open(open: int) -> void:
	if open != open_structures:
		open_structures = open
		structures_open.emit(open)


# Main thread: placed nests stop asking to be placed; then whoever listens hears of it.
func _on_nests_read(destroyed: int, placed: Dictionary[int, Vector2]) -> void:
	for slot: int in placed:
		_nest_requests.erase(slot)
		structure_positions[slot] = placed[slot]
	for slot: int in STRUCTURE_SLOTS:
		if destroyed & (1 << slot) and not placed.has(slot):
			structure_positions.erase(slot)
	structures_reported.emit(destroyed, placed)


# Buildings block enemies only in the game (the perf scene's turret spiral would wall them in).
# Render thread: the horde's counters of a tick.
func _on_horde_read(alive: int, core_hits: int, spawned: int, killed: int) -> void:
	_apply_horde_read.call_deferred(alive, core_hits, spawned, killed)


func _apply_horde_read(alive: int, core_hits: int, spawned: int, killed: int) -> void:
	horde_alive = alive
	horde_spawned_total += spawned
	horde_core_total += core_hits
	horde_killed_total += killed
	horde_read.emit(alive, core_hits, spawned, killed)


func _buildings_block() -> bool:
	return not use_turret_spiral


func _report_gpu_time() -> void:
	if _rd == null:
		return
	var start_ns: int = -1
	var end_ns: int = -1
	var marks: Dictionary[String, int] = {}
	for i: int in _rd.get_captured_timestamps_count():
		var timestamp_name: String = _rd.get_captured_timestamp_name(i)
		if timestamp_name == TIMESTAMP_START:
			start_ns = _rd.get_captured_timestamp_gpu_time(i)
		elif timestamp_name == TIMESTAMP_END:
			end_ns = _rd.get_captured_timestamp_gpu_time(i)
		elif timestamp_name in [TIMESTAMP_TURRETS, TIMESTAMP_BULLETS, TIMESTAMP_LIGHT, TIMESTAMP_HORDE, TIMESTAMP_HORDE_END, TIMESTAMP_CANOPY, TIMESTAMP_LIGHT_END]:
			marks[timestamp_name] = _rd.get_captured_timestamp_gpu_time(i)
	if marks.has(TIMESTAMP_HORDE) and marks.has(TIMESTAMP_HORDE_END):
		_set_pass_ms.call_deferred({"horde": (marks[TIMESTAMP_HORDE_END] - marks[TIMESTAMP_HORDE]) / 1.0e6} as Dictionary[String, float])
	if marks.has(TIMESTAMP_TURRETS) and marks.has(TIMESTAMP_BULLETS) and marks.has(TIMESTAMP_CANOPY) and marks.has(TIMESTAMP_LIGHT):
		_set_pass_ms.call_deferred({
			"turrets": (marks[TIMESTAMP_BULLETS] - marks[TIMESTAMP_TURRETS]) / 1.0e6,
			"bullets": (marks[TIMESTAMP_CANOPY] - marks[TIMESTAMP_BULLETS]) / 1.0e6,
			"canopy": (marks[TIMESTAMP_LIGHT] - marks[TIMESTAMP_CANOPY]) / 1.0e6,
		} as Dictionary[String, float])
	if marks.has(TIMESTAMP_LIGHT) and marks.has(TIMESTAMP_LIGHT_END):
		# The light map's three passes and the light pass.
		_set_pass_ms.call_deferred({"light": (marks[TIMESTAMP_LIGHT_END] - marks[TIMESTAMP_LIGHT]) / 1.0e6} as Dictionary[String, float])
	if start_ns >= 0 and end_ns >= start_ns:
		gpu_time_measured.emit.call_deferred((end_ns - start_ns) / 1.0e6)


func _free_gpu() -> void:
	if _rd == null:
		return
	if _horde_buffers != null:
		_horde_buffers.free_gpu() # The same layer as _horde when the horde is on.
	# Freeing a shader also frees its pipelines and uniform sets.
	for shader: RID in _shaders:
		_rd.free_rid(shader)
	for rid: RID in [_world_tex, _height_tex, _color_tex, _lit_tex, _light_map_a, _light_map_b, _cost_tex, _dist_a, _dist_b, _sap_cost_tex, _sap_dist_a, _sap_dist_b, _fly_cost_tex, _fly_dist_a, _fly_dist_b,
			_dig_cost_tex, _dig_dist_a, _dig_dist_b] + _route_dist_a + _route_dist_b + [_agents_buf, _damage_buf,
			_xp_gain_buf, _blasts_buf, _debris_buf, _bullets_buf, _variants_buf, _bin_counts_buf, _bin_items_buf, _turrets_buf, _stats_buf, _vis_tex, _vis_build_tex, _memory_tex,
			_occupancy_tex, _building_damage_buf, _paints_buf, _status_buf, _report_buf, _agent_status_buf, _sight_tex, _masks_buf, _probe_buf, _cave_buf,
			_regions_buf, _sites_buf, _biome_table_buf, _biome_tex, _deco_tex, _canopy_tex, _reveal_tex]:
		if rid.is_valid():
			_rd.free_rid(rid)
	_shaders.clear()


# --- Helpers ----------------------------------------------------------------

func _make_shader(file: RDShaderFile) -> RID:
	var spirv: RDShaderSPIRV = file.get_spirv()
	if spirv.compile_error_compute != "":
		push_error("%s: %s" % [file.resource_path, spirv.compile_error_compute])
	var shader: RID = _rd.shader_create_from_spirv(spirv)
	_shaders.append(shader)
	return shader


func _make_texture(size: int, format: RenderingDevice.DataFormat, usage: int, data: PackedByteArray) -> RID:
	var fmt: RDTextureFormat = RDTextureFormat.new()
	fmt.width = size
	fmt.height = size
	fmt.format = format
	fmt.usage_bits = usage
	var initial: Array[PackedByteArray] = []
	if not data.is_empty():
		initial.append(data)
	return _rd.texture_create(fmt, RDTextureView.new(), initial)


func _image(binding: int, texture_rid: RID) -> RDUniform:
	var uniform: RDUniform = RDUniform.new()
	uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	uniform.binding = binding
	uniform.add_id(texture_rid)
	return uniform


func _buffer(binding: int, buffer_rid: RID) -> RDUniform:
	var uniform: RDUniform = RDUniform.new()
	uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	uniform.binding = binding
	uniform.add_id(buffer_rid)
	return uniform


func _zero_buffer(size_bytes: int) -> RID:
	var zeros: PackedByteArray = PackedByteArray()
	zeros.resize(size_bytes)
	return _rd.storage_buffer_create(size_bytes, zeros)


func _joined(first: Array[RDUniform], second: Array[RDUniform]) -> Array[RDUniform]:
	var all: Array[RDUniform] = first.duplicate()
	all.append_array(second)
	return all


func _make_set(shader: RID, uniforms: Array[RDUniform]) -> RID:
	return _rd.uniform_set_create(uniforms, shader, 0)


# Workgroups for a pass that runs one group per building slot ([param slots] of them): rows of
# SLOT_GROUP_ROW groups, since a dispatch may have at most MAX_GROUPS groups each way. The
# shader takes its slot as gl_WorkGroupID.y * gl_NumWorkGroups.x + gl_WorkGroupID.x.
func _slot_groups(slots: int) -> Vector2i:
	return Vector2i(mini(slots, SLOT_GROUP_ROW), ceili(slots / float(SLOT_GROUP_ROW)))


func _dispatch(list: int, pipeline: RID, uniform_set: RID, push: PackedByteArray, groups_x: int, groups_y: int,
		groups_z: int = 1) -> void:
	_rd.compute_list_bind_compute_pipeline(list, pipeline)
	_rd.compute_list_bind_uniform_set(list, uniform_set, 0)
	_rd.compute_list_set_push_constant(list, push, push.size())
	_rd.compute_list_dispatch(list, groups_x, groups_y, groups_z)
	_rd.compute_list_add_barrier(list)


# Ends the current compute list ([param _list]), captures timestamp [param mark_name] and begins the next.
func _split_list(_list: int, mark_name: String) -> int:
	_rd.compute_list_end()
	_rd.capture_timestamp(mark_name)
	return _rd.compute_list_begin()


func _set_pass_ms(times: Dictionary[String, float]) -> void:
	for key: String in times:
		pass_ms[key] = lerpf(pass_ms.get(key, times[key]), times[key], 0.02) # ~1 s window at 60 ticks.


## Packs ints and floats as 4-byte push-constant values, padded to a multiple of 16 bytes.
static func _push(values: Array) -> PackedByteArray:
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(ceili(values.size() / 4.0) * 16)
	for i: int in values.size():
		var value: Variant = values[i]
		if value is float:
			bytes.encode_float(i * 4, value)
		else:
			bytes.encode_s32(i * 4, value)
	return bytes
