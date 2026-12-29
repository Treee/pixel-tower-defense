class_name ScenarioTest
extends GutTest
## Base for scenario tests (2026-12-16): the whole game (main.tscn, GPU world included) started
## on a fixed map and seed, changed through PlayerActions like a player would, and checked in
## game time. Needs a window (the GPU sim needs a renderer), so these run apart from the
## headless unit tests: see run_scenarios.ps1 in this folder.
##
## A test: `await start_game()`, act (place, spawn...), `await run_for(seconds)` or
## `await run_until(...)`, then assert. Waves are off unless asked for (sandbox), the bot is
## off, and the game runs at 1x, at most MAX_FPS frames a second.
##
## Maps are blank unless a test asks for the slice's cocoon map (user, 2026-12-16): flat empty
## ground everywhere (the core's hollow covers the whole map), no water, ore, tunnels or dens,
## so only what the test puts there matters.
##
## Blank maps are a small bounded arena (user, 2026-12-21): ARENA px square round the core
## unless a test sets [member arena] before start_game, so the GPU works only where the test
## acts. The core's own pickup is off (drops stay where they fall unless a test sets
## [member core_pickup]). The camera frames the arena with the HUD, input tools and lighting
## off; a failing test saves a screenshot (snap() saves one on purpose) into SHOTS_DIR.

const MAIN_SCENE: String = "res://game/main.tscn"
## Flat land with nothing on it; the whole map is cleared ground (start_game sets a hollow past its corners).
const BLANK_TERRAIN: TerrainSettings = preload("res://test/scenarios/blank_terrain.tres")
## The underground cave world (main.tscn's default map until 2026-12-22, now the surface).
const CAVE_TERRAIN: TerrainSettings = preload("res://game/data/cave_terrain.tres")
## The blank arena's side in px (user, 2026-12-21). Any size works; it is rounded up to a
## multiple of ARENA_STEP (the masks pack 4 px a word, the horde's bins are 16 px).
const ARENA: int = 192
const ARENA_STEP: int = 16
## Where screenshots go (cleared at the start of each run); the log prints each file's path.
const SHOTS_DIR: String = "user://scenario_shots"
## Frame cap for scenario runs (user, 2026-12-16): with --fixed-fps 60 that is 2x real time.
const MAX_FPS: int = 120
## The cocoon map's seed and the run's seed when a test doesn't pick its own.
const MAP_SEED: int = 4242
const RUN_SEED: int = 777

var main: Main
var actions: PlayerActions
var buildings: Buildings
var run_state: RunState
var waves: WaveDirector
var world: GpuWorld
var core_at: Vector2
## Totals from the world's per-tick stats since the game started.
var kills: int = 0
var core_damage: int = 0
var picked_rubble: int = 0
## Kills of each tick that had any, oldest first: several enemies killed by one shot show as
## one entry.
var kill_ticks: Array[int] = []
## The HP of the enemy picked with follow_enemy, every tick the probe saw it, oldest first
## (the last entry is 0 or less once it died).
var followed_hp: Array[float] = []
## The followed enemy's statuses (StatusCatalog bits) and position, every tick next to followed_hp.
var followed_statuses: Array[int] = []
var followed_positions: Array[Vector2] = []
var _followed: ProbeResult.Enemy
## Every action taken through PlayerActions: [action, details].
var acted: Array[Array] = []
## Game seconds since start_game.
var game_time: float = 0.0
## Set before start_game to keep the run's turret locks (only for testing the locks
## themselves); otherwise every turret starts unlocked.
var keep_locks: bool = false
## Set before start_game to keep the core's pickup (it takes every pile in its hollow, 2% a
## tick, which on a blank map is the whole arena); off, drops stay where they fall.
var core_pickup: bool = false
## Set before start_game for a blank arena of another size (px); 0 = main.tscn's full size
## (perf tests at scale). Maps that aren't blank always keep main.tscn's size.
var arena: int = ARENA
## The world's side in px, set by start_game.
var world_px: int = 0
static var _shots_cleared: bool = false


## Starts a fresh game on a blank map, or with [param blank] false on the slice's cocoon map
## (rock, tunnel, dens). [param hollow] overrides the hollow (world px; on a blank map it
## otherwise covers the whole arena). [param waves_on] keeps
## the wave timer; [param configure] gets main before it enters the tree (before its _ready),
## to change exports such as den or nest counts.
func start_game(blank: bool = true, waves_on: bool = false, configure: Callable = Callable(),
		hollow: float = -1.0, map_seed: int = MAP_SEED, run_seed: int = RUN_SEED) -> void:
	MapSetup.clear()
	MapSetup.map_seed = map_seed
	MapSetup.run_seed = run_seed
	BotPlayer.stay_on = false
	var scene: PackedScene = load(MAIN_SCENE)
	main = scene.instantiate()
	var gpu: GpuWorld = main.get_node("GpuWorld") as GpuWorld
	if blank:
		if arena > 0:
			gpu.world_size = ceili(arena / float(ARENA_STEP)) * ARENA_STEP
		# The hollow reaches past the corners (the whole arena is cleared ground) unless the
		# test picks one (the core picks up drops in all of its hollow).
		MapSetup.hollow = hollow if hollow > 0.0 else gpu.world_size * 0.75
		MapSetup.terrain = BLANK_TERRAIN
		var dens: DenDirector = main.get_node("DenDirector") as DenDirector
		dens.min_dens = 0
		dens.max_dens = 0
	else:
		MapSetup.hollow = hollow
	if configure.is_valid():
		configure.call(main)
	add_child(main)
	actions = main.player_actions
	buildings = main.buildings
	run_state = main.run_state
	waves = main.wave_director
	world = main.gpu_world
	world_px = world.world_size
	core_at = Vector2(world_px, world_px) * 0.5
	kills = 0
	core_damage = 0
	picked_rubble = 0
	kill_ticks.clear()
	followed_hp.clear()
	followed_statuses.clear()
	followed_positions.clear()
	_followed = null
	acted.clear()
	game_time = 0.0
	world.tick_stats.connect(_on_tick_stats)
	world.probe_read.connect(_on_probe_read)
	actions.acted.connect(func(action: StringName, details: Dictionary) -> void: acted.append([action, details]))
	main.bot_player.set_active(false)
	if not waves_on:
		waves.set_sandbox(true)
	main.set_time(false, 1.0)
	# Tests check behavior, not progression (user, 2026-12-18): every turret is usable.
	if not keep_locks:
		run_state.unlock_all()
	Engine.max_fps = MAX_FPS
	# Tests act through PlayerActions, not the mouse: the input tools are off (a mouse over the
	# window can't place anything, no ghost is drawn). Lighting and post effects are only looks.
	main.hud.visible = false
	main.build_controller.process_mode = Node.PROCESS_MODE_DISABLED
	main.build_controller.visible = false
	main.sandbox_input.process_mode = Node.PROCESS_MODE_DISABLED
	world.lighting = false
	if not core_pickup:
		world.collect_radius = 0.0
	main.post_fx.visible = false
	look_at(Vector2.ZERO, world_px * 0.5)
	# The map is generated on the GPU; placement needs the first masks (about a second).
	var masks_ready: bool = await run_until(func() -> bool: return main.masks.is_ready(), 10.0)
	assert_true(masks_ready, "the world masks arrived")


## start_game on the cave world at full size (main.tscn's default map is the surface).
func start_cave_game() -> void:
	await start_game(false, false, func(game: Main) -> void:
		(game.get_node("GpuWorld") as GpuWorld).terrain = CAVE_TERRAIN)


func after_each() -> void:
	if is_instance_valid(main) and is_failing():
		await snap("failed")
	if is_instance_valid(main):
		main.queue_free()
		main = null
		await get_tree().process_frame
		await get_tree().process_frame
	MapSetup.clear()
	keep_locks = false
	core_pickup = false
	arena = ARENA
	Engine.time_scale = 1.0


# --- Seeing it ----------------------------------------------------------------------------

## Points the camera at [param offset] from the core, zoomed so [param radius] px each way
## fit the window's height.
func look_at(offset: Vector2, radius: float) -> void:
	main.camera.position = core_at + offset
	main.camera.zoom = Vector2.ONE * (main.get_viewport_rect().size.y / (radius * 2.0))


## Saves what the window shows as SHOTS_DIR/<file>_<test>_<label>.png and prints its path.
func snap(label: String = "") -> void:
	if not _shots_cleared:
		_shots_cleared = true
		if DirAccess.dir_exists_absolute(SHOTS_DIR):
			for file: String in DirAccess.get_files_at(SHOTS_DIR):
				DirAccess.remove_absolute(SHOTS_DIR.path_join(file))
		DirAccess.make_dir_recursive_absolute(SHOTS_DIR)
	# The frame being shown is the last one drawn: wait for one with the current state.
	await RenderingServer.frame_post_draw
	var test_name: String = gut.get_current_test_object().name if gut.get_current_test_object() != null else "test"
	var file: String = "%s_%s%s.png" % [get_script().resource_path.get_file().get_basename(), test_name,
		"" if label.is_empty() else "_" + label]
	var path: String = SHOTS_DIR.path_join(file)
	var image: Image = get_viewport().get_texture().get_image()
	if image.save_png(path) == OK:
		gut.p("screenshot: %s" % ProjectSettings.globalize_path(path))


# --- Time ---------------------------------------------------------------------------------

## Lets [param seconds] of game time pass (scaled by the game speed; run with --fixed-fps for
## repeatable steps).
func run_for(seconds: float) -> void:
	var left: float = seconds
	while left > 0.0:
		await get_tree().process_frame
		var step: float = get_process_delta_time()
		left -= step
		game_time += step


## Lets one frame pass (1/60 game second at 1x with --fixed-fps 60).
func next_frame() -> void:
	await get_tree().process_frame
	game_time += get_process_delta_time()


## Runs until [param done] returns true or [param max_seconds] of game time pass; returns
## whether it came true.
func run_until(done: Callable, max_seconds: float) -> bool:
	var left: float = max_seconds
	while not done.call():
		if left <= 0.0:
			return false
		await get_tree().process_frame
		var step: float = get_process_delta_time()
		left -= step
		game_time += step
	return true


## Runs for [param seconds] of game time and returns the CPU cost per part (FrameCosts) and
## the real frame time of every frame in it.
func measure(seconds: float) -> FrameStats:
	var stats: FrameStats = FrameStats.new()
	var left: float = seconds
	var last_usec: int = Time.get_ticks_usec()
	while left > 0.0:
		await get_tree().process_frame
		var now: int = Time.get_ticks_usec()
		stats.add(FrameCosts.last, now - last_usec)
		last_usec = now
		var step: float = get_process_delta_time()
		left -= step
		game_time += step
	return stats


# --- Acting and setting up ----------------------------------------------------------------

## Builds a [param kind] at [param offset] from the core through PlayerActions (rules and
## costs as for the player); returns the slot or BuildingLayout.NO_BUILDING.
func build_at(offset: Vector2, kind: int) -> int:
	return actions.build(core_at + offset, kind)


## Puts a [param kind] at [param offset] from the core and finishes it at once, free: for
## setting a scene up, not for testing costs or sight.
func place_built(offset: Vector2, kind: int) -> int:
	var at: Vector2 = (core_at + offset).floor() + Vector2(0.5, 0.5)
	if not buildings.layout.can_place(at) or not actions.open_ground(at, kind):
		return BuildingLayout.NO_BUILDING
	var slot: int = buildings.place(at, kind)
	buildings.debug_complete(slot)
	return slot


## Spawns [param count] enemies of [param variant] at [param offset] from the core (at wave
## [param level]'s HP).
func spawn(variant: EnemyVariant, count: int, offset: Vector2, level: int = 1) -> void:
	world.spawn_custom(variant, waves.plan_for(level).hp_scale, count, GpuWorld.SpawnMode.POINT, core_at + offset)


## Pixel horde: spawns about [param count] Swarm of [param element] (ElementCatalog; NONE = plain)
## as stacks round [param offset] from the core (at wave [param level]'s HP). The game's waves,
## nests and dens send Swarm this way.
func spawn_horde(count: int, offset: Vector2, level: int = 1, element: int = ElementCatalog.NONE) -> void:
	spawn_horde_of(enemy(EnemyCatalog.SWARM, element), count, offset, level)


## Pixel horde: spawns about [param count] of [param variant] (one the horde holds: Swarm or a
## plain digger, GpuWorld.routes_to_horde) as stacks round [param offset] from the core.
func spawn_horde_of(variant: EnemyVariant, count: int, offset: Vector2, level: int = 1) -> void:
	assert(GpuWorld.routes_to_horde(variant), "the horde holds this variant")
	world.set_horde_kind(HordeLayer.kind_for(variant), variant, waves.plan_for(level).hp_scale)
	world.spawn_horde(core_at + offset, count, HordeLayer.kind_for(variant))


## Spawns one [param variant] made still (it never moves: a target) exactly at [param offset]
## from the core (at wave [param level]'s HP), and waits for the tick that puts it there.
## Spawn spots are one per tick, so each still enemy takes its own call.
func spawn_still(variant: EnemyVariant, offset: Vector2, level: int = 1) -> void:
	variant.still = true
	spawn(variant, 1, offset.floor() + Vector2(0.5, 0.5), level)
	await get_tree().physics_frame
	await get_tree().physics_frame


## Follows the enemy at [param offset] from the core (it must be in sight) with the world probe,
## like a clicked enemy card: from then on [member followed_hp] gets its HP every tick.
## Returns whether an enemy was found there.
func follow_enemy(offset: Vector2, max_seconds: float = 3.0) -> bool:
	main.probe_by_mouse = false # The test aims the probe now.
	_followed = null
	followed_hp.clear()
	followed_statuses.clear()
	followed_positions.clear()
	world.probe_follow = -1
	world.probe_at = core_at + offset.floor() + Vector2(0.5, 0.5)
	world.probing = true
	var found: Array[ProbeResult.Enemy] = []
	var look: Callable = func(result: ProbeResult) -> void:
		# Readbacks lag a tick or two: skip a result still following the last enemy or probing
		# the last spot (it would hand back the enemy followed before).
		if result.hovered != null and found.is_empty() and result.follow_asked == -1 \
				and result.hovered.position.distance_to(world.probe_at) <= 8.0:
			found.append(result.hovered)
	world.probe_read.connect(look)
	var seen: bool = await run_until(func() -> bool: return not found.is_empty(), max_seconds)
	world.probe_read.disconnect(look)
	world.probing = false
	if seen:
		_followed = found[0]
		world.probe_follow = _followed.index
	return seen


## The followed enemy's agent index (-1 when none), for GpuWorld.debug_set_status.
func followed_index() -> int:
	return _followed.index if _followed != null else -1


## Whether the followed enemy had [param status] (StatusCatalog) on any tick seen so far, from
## entry [param from] on.
func followed_had(status: int, from: int = 0) -> bool:
	for i: int in range(from, followed_statuses.size()):
		if followed_statuses[i] & (1 << status):
			return true
	return false


## The damage of each hit the followed enemy took so far (drops in its HP between ticks).
func followed_hits() -> Array[float]:
	var hits: Array[float] = []
	for i: int in range(1, followed_hp.size()):
		var lost: float = followed_hp[i - 1] - followed_hp[i]
		if lost > 0.001:
			hits.append(lost)
	return hits


## An enemy variant: [param kind] (EnemyCatalog), [param element] (ElementCatalog), and its body
## [param size] in px (0 = the kind's own size; bigger bodies have more HP).
static func enemy(kind: int = EnemyCatalog.SWARM, element: int = ElementCatalog.NONE, size: int = 0) -> EnemyVariant:
	var variant: EnemyVariant = EnemyVariant.new(kind)
	variant.element = element
	if size > 0:
		variant.size = size
	return variant


## Asserts [param more] is clearly above [param less]: at least [param factor] times it (runs
## aren't deterministic, so compare with a wide margin, never on a borderline count). Prints both.
func assert_clearly_more(more: float, less: float, factor: float, text: String) -> void:
	assert_gt(more, less * factor, "%s (%s vs %s, wanted %.1fx)" % [text, str(more), str(less), factor])


## The actions of one name taken so far (their details).
func actions_named(action: StringName) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for entry: Array in acted:
		if entry[0] == action:
			found.append(entry[1])
	return found


func rubble() -> int:
	return run_state.amount_of(ResourceCatalog.RUBBLE)


func _on_tick_stats(damage: int, killed: int, rubble_in: int, _alive: int, _ore: int, _acid_ate: int) -> void:
	kills += killed
	if killed > 0:
		kill_ticks.append(killed)
	core_damage += damage
	picked_rubble += rubble_in


func _on_probe_read(result: ProbeResult) -> void:
	if _followed == null or result.follow_asked != _followed.index:
		return
	var seen: ProbeResult.Enemy = result.followed
	# A dead enemy's slot can hold a new one later: the seed tells them apart.
	var same: bool = seen != null and seen.agent_seed == _followed.agent_seed
	followed_hp.append(seen.hp if same else 0.0)
	followed_statuses.append(seen.statuses if same else 0)
	followed_positions.append(seen.position if same else Vector2.ZERO)
	if not same or seen.hp <= 0.0:
		world.probe_follow = -1
		_followed = null
