# ScenarioTest

`test/scenarios/scenario_test.gd` · extends `GutTest`

Base for scenario tests (2026-12-16): the whole game (main.tscn, GPU world included) started on a fixed map and seed, changed through PlayerActions like a player would, and checked in game time. Needs a window (the GPU sim needs a renderer), so these run apart from the headless unit tests: see run_scenarios.ps1 in this folder.

A test: `await start_game()`, act (place, spawn...), `await run_for(seconds)` or `await run_until(...)`, then assert. Waves are off unless asked for (sandbox), the bot is off, and the game runs at 1x, at most MAX_FPS frames a second.

Maps are blank unless a test asks for the slice's cocoon map (user, 2026-12-16): flat empty ground everywhere (the core's hollow covers the whole map), no water, ore, tunnels or dens, so only what the test puts there matters.

Blank maps are a small bounded arena (user, 2026-12-21): ARENA px square round the core unless a test sets `arena` before start_game, so the GPU works only where the test acts. The core's own pickup is off (drops stay where they fall unless a test sets `core_pickup`). The camera frames the arena with the HUD, input tools and lighting off; a failing test saves a screenshot (snap() saves one on purpose) into SHOTS_DIR.

## Properties

- `main: Main`
- `actions: PlayerActions`
- `buildings: Buildings`
- `run_state: RunState`
- `waves: WaveDirector`
- `world: GpuWorld`
- `core_at: Vector2`
- `kills: int = 0`: Totals from the world's per-tick stats since the game started.
- `core_damage: int = 0`
- `picked_rubble: int = 0`
- `kill_ticks: Array[int] = []`: Kills of each tick that had any, oldest first: several enemies killed by one shot show as one entry.
- `followed_hp: Array[float] = []`: The HP of the enemy picked with follow_enemy, every tick the probe saw it, oldest first (the last entry is 0 or less once it died).
- `followed_statuses: Array[int] = []`: The followed enemy's statuses (StatusCatalog bits) and position, every tick next to followed_hp.
- `followed_positions: Array[Vector2] = []`
- `acted: Array[Array] = []`: Every action taken through PlayerActions: [action, details].
- `game_time: float = 0.0`: Game seconds since start_game.
- `keep_locks: bool = false`: Set before start_game to keep the run's turret locks (only for testing the locks themselves); otherwise every turret starts unlocked.
- `core_pickup: bool = false`: Set before start_game to keep the core's pickup (it takes every pile in its hollow, 2% a tick, which on a blank map is the whole arena); off, drops stay where they fall.
- `arena: int = ARENA`: Set before start_game for a blank arena of another size (px); 0 = main.tscn's full size (perf tests at scale). Maps that aren't blank always keep main.tscn's size.
- `world_px: int = 0`: The world's side in px, set by start_game.

## Constants

- `BLANK_TERRAIN: TerrainSettings = preload("res://test/scenarios/blank_terrain.tres")`: Flat land with nothing on it; the whole map is cleared ground (start_game sets a hollow past its corners).
- `CAVE_TERRAIN: TerrainSettings = preload("res://game/data/cave_terrain.tres")`: The underground cave world (main.tscn's default map until 2026-12-22, now the surface).
- `ARENA: int = 192`: The blank arena's side in px (user, 2026-12-21). Any size works; it is rounded up to a multiple of ARENA_STEP (the masks pack 4 px a word, the horde's bins are 16 px).
- `SHOTS_DIR: String = "user://scenario_shots"`: Where screenshots go (cleared at the start of each run); the log prints each file's path.
- `MAX_FPS: int = 120`: Frame cap for scenario runs (user, 2026-12-16): with --fixed-fps 60 that is 2x real time.
- `MAP_SEED: int = 4242`: The cocoon map's seed and the run's seed when a test doesn't pick its own.

Also: `MAIN_SCENE: String = "res://game/main.tscn"`, `ARENA_STEP: int = 16`, `RUN_SEED: int = 777`

## Methods

- `start_game(blank: bool = true, waves_on: bool = false, configure: Callable = Callable(), hollow: float = -1.0, map_seed: int = MAP_SEED, run_seed: int = RUN_SEED) -> void`: Starts a fresh game on a blank map, or with *blank* false on the slice's cocoon map (rock, tunnel, dens). *hollow* overrides the hollow (world px; on a blank map it otherwise covers the whole arena). *waves_on* keeps the wave timer; *configure* gets main before it enters the tree (before its _ready), to change exports such as den or nest counts.
- `start_cave_game() -> void`: start_game on the cave world at full size (main.tscn's default map is the surface).
- `after_each() -> void`
- `look_at(offset: Vector2, radius: float) -> void`: Points the camera at *offset* from the core, zoomed so *radius* px each way fit the window's height.
- `snap(label: String = "") -> void`: Saves what the window shows as SHOTS_DIR/<file>_<test>_<label>.png and prints its path.
- `run_for(seconds: float) -> void`: Lets *seconds* of game time pass (scaled by the game speed; run with --fixed-fps for repeatable steps).
- `next_frame() -> void`: Lets one frame pass (1/60 game second at 1x with --fixed-fps 60).
- `run_until(done: Callable, max_seconds: float) -> bool`: Runs until *done* returns true or *max_seconds* of game time pass; returns whether it came true.
- `measure(seconds: float) -> FrameStats`: Runs for *seconds* of game time and returns the CPU cost per part (FrameCosts) and the real frame time of every frame in it.
- `build_at(offset: Vector2, kind: int) -> int`: Builds a *kind* at *offset* from the core through PlayerActions (rules and costs as for the player); returns the slot or BuildingLayout.NO_BUILDING.
- `place_built(offset: Vector2, kind: int) -> int`: Puts a *kind* at *offset* from the core and finishes it at once, free: for setting a scene up, not for testing costs or sight.
- `spawn(variant: EnemyVariant, count: int, offset: Vector2, level: int = 1) -> void`: Spawns *count* enemies of *variant* at *offset* from the core (at wave *level*'s HP).
- `spawn_horde(count: int, offset: Vector2, level: int = 1, element: int = ElementCatalog.NONE) -> void`: Pixel horde: spawns about *count* Swarm of *element* (ElementCatalog; NONE = plain) as stacks round *offset* from the core (at wave *level*'s HP). The game's waves, nests and dens send Swarm this way.
- `spawn_horde_of(variant: EnemyVariant, count: int, offset: Vector2, level: int = 1) -> void`: Pixel horde: spawns about *count* of *variant* (one the horde holds: Swarm or a plain digger, GpuWorld.routes_to_horde) as stacks round *offset* from the core.
- `spawn_still(variant: EnemyVariant, offset: Vector2, level: int = 1) -> void`: Spawns one *variant* made still (it never moves: a target) exactly at *offset* from the core (at wave *level*'s HP), and waits for the tick that puts it there. Spawn spots are one per tick, so each still enemy takes its own call.
- `follow_enemy(offset: Vector2, max_seconds: float = 3.0) -> bool`: Follows the enemy at *offset* from the core (it must be in sight) with the world probe, like a clicked enemy card: from then on `followed_hp` gets its HP every tick. Returns whether an enemy was found there.
- `followed_index() -> int`: The followed enemy's agent index (-1 when none), for GpuWorld.debug_set_status.
- `followed_had(status: int, from: int = 0) -> bool`: Whether the followed enemy had *status* (StatusCatalog) on any tick seen so far, from entry *from* on.
- `followed_hits() -> Array[float]`: The damage of each hit the followed enemy took so far (drops in its HP between ticks).
- `static enemy(kind: int = EnemyCatalog.SWARM, element: int = ElementCatalog.NONE, size: int = 0) -> EnemyVariant`: An enemy variant: *kind* (EnemyCatalog), *element* (ElementCatalog), and its body *size* in px (0 = the kind's own size; bigger bodies have more HP).
- `assert_clearly_more(more: float, less: float, factor: float, text: String) -> void`: Asserts *more* is clearly above *less*: at least *factor* times it (runs aren't deterministic, so compare with a wide margin, never on a borderline count). Prints both.
- `actions_named(action: StringName) -> Array[Dictionary]`: The actions of one name taken so far (their details).
- `rubble() -> int`

## Private methods

`_on_tick_stats`, `_on_probe_read`

## Uses

[BotPlayer](BotPlayer.md), [BuildingLayout](BuildingLayout.md), [Buildings](Buildings.md), [DenDirector](DenDirector.md), [ElementCatalog](ElementCatalog.md), [EnemyCatalog](EnemyCatalog.md), [EnemyVariant](EnemyVariant.md), [FrameCosts](FrameCosts.md), [FrameStats](FrameStats.md), [GpuWorld](GpuWorld.md), [HordeLayer](HordeLayer.md), [Main](Main.md), [MapSetup](MapSetup.md), [PlayerActions](PlayerActions.md), [ProbeResult](ProbeResult.md), [ResourceCatalog](ResourceCatalog.md), [RunState](RunState.md), [TerrainSettings](TerrainSettings.md), [WaveDirector](WaveDirector.md)

## Tested by

[bench_bot_scenarios](bench_bot_scenarios.md), [bench_noise_scenarios](bench_noise_scenarios.md), [bench_overlay_scenarios](bench_overlay_scenarios.md), [bench_pace_scenarios](bench_pace_scenarios.md), [bench_scale_scenarios](bench_scale_scenarios.md), [bench_surface_scenarios](bench_surface_scenarios.md), [test_beam_scenarios](test_beam_scenarios.md), [test_boss_scenarios](test_boss_scenarios.md), [test_building_scenarios](test_building_scenarios.md), [test_canopy_scenarios](test_canopy_scenarios.md), [test_cave_scenarios](test_cave_scenarios.md), [test_chip_scenarios](test_chip_scenarios.md), [test_combat_scenarios](test_combat_scenarios.md), [test_dig_scenarios](test_dig_scenarios.md), [test_extractor_scenarios](test_extractor_scenarios.md), [test_grove_scenarios](test_grove_scenarios.md), [test_hardness_scenarios](test_hardness_scenarios.md), [test_horde_digger_scenarios](test_horde_digger_scenarios.md), [test_horde_element_scenarios](test_horde_element_scenarios.md), [test_horde_flyer_scenarios](test_horde_flyer_scenarios.md), [test_horde_scenarios](test_horde_scenarios.md), [test_lifetime_scenarios](test_lifetime_scenarios.md), [test_material_scenarios](test_material_scenarios.md), [test_overlay_scenarios](test_overlay_scenarios.md), [test_pause_menu_scenarios](test_pause_menu_scenarios.md), [test_perf_scenarios](test_perf_scenarios.md), [test_pickup_scenarios](test_pickup_scenarios.md), [test_pocket_scenarios](test_pocket_scenarios.md), [test_power_scenarios](test_power_scenarios.md), [test_refinery_scenarios](test_refinery_scenarios.md), [test_status_scenarios](test_status_scenarios.md), [test_surface_scenarios](test_surface_scenarios.md), [test_target_scenarios](test_target_scenarios.md), [test_terrain_scenarios](test_terrain_scenarios.md), [test_undiscovered_scenarios](test_undiscovered_scenarios.md)
