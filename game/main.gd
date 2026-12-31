class_name Main
extends Node2D
## The playable slice. Only wires the parts together: world, run state, waves, building,
## HUD, camera and the debug overlay. Also owns game speed: Engine.time_scale scales every
## delta (waves, packets, the GPU sim's tick count), 0 while paused. A run starts paused so
## the player can build first.

## Game speeds the player steps through.
const SPEEDS: Array[float] = [0.5, 1.0, 2.0, 3.0]
## Waves shown in the debug overlay's tuning readout.
const REPORT_WAVES: int = 6
## Real seconds between refreshes of the HUD's resource row.
const RESOURCES_REFRESH: float = 0.25
## Cloud shadow strength the debug panel's switch turns back on (GpuWorld.cloud_shadows).
const CLOUD_SHADOWS: float = 0.3

@export var pan_speed: float = 300.0
@export var zoom_step: float = 1.15
@export var min_zoom: float = 1.0
@export var max_zoom: float = 24.0
## Frames longer than this (real ms) are logged with what cost the most (0 = off).
@export var spike_ms: float = 50.0
## Heat per HP of damage enemies take, on the activity map (the bot's fronts).
@export var heat_per_damage: float = 1.0
## How long a den waking stays in the alert strip (real seconds).
@export var den_alert_seconds: float = 30.0
## How long the alert showing where the enemies come from stays at a run's start (real seconds).
@export var front_alert_seconds: float = 90.0
@export_group("Noise")
## Whether what the player does makes noise that stirs nests and wakes dens. Off as a trial (user,
## 2026-12-30, DESIGN.md "Enemy flow"): nests stream at their normal rate, dens wake only when hit
## or built near, and there is no Noise overlay. Set it before the scene starts.
@export var noise_on: bool = false
## Noise (DESIGN.md "Stream, surges and noise"; revised 2026-12-17: rock loud, shots quiet):
## per rock pixel the player's turrets and blasts break (ore counts double, see
## ROCK_NOISE_* in common.glslinc); per shot a turret is loaded with, by kind (gun, railgun,
## mortar, pulse, flame); per build power of a finished building.
@export var noise_per_rock: float = 1.0
@export var noise_per_shot: PackedFloat32Array = PackedFloat32Array([0.15, 0.6, 0.9, 0.2, 0.08])
@export var noise_per_build_power: float = 0.5
## NoiseMap: seconds to fade to half, and how fast it spreads (see NoiseMap.spread).
@export var noise_half_life: float = 90.0
@export var noise_spread: float = 2.0
## How much noise solid rock still carries (0..1 of open ground; NoiseMap.rock_carry).
@export var noise_rock_carry: float = 0.05
## Noise at which the Noise overlay's cloud reaches its loudest color (NoiseLayer).
@export var noise_overlay_full: float = 40.0
@export_group("")

@onready var gpu_world: GpuWorld = $GpuWorld
@onready var world_sprite: Sprite2D = $WorldSprite
@onready var camera: Camera2D = $Camera
@onready var run_state: RunState = $RunState
@onready var wave_director: WaveDirector = $WaveDirector
@onready var build_controller: BuildController = $BuildController
@onready var player_actions: PlayerActions = $PlayerActions
@onready var buildings: Buildings = $Buildings
@onready var hud: Hud = $Hud
@onready var debug_overlay: DebugOverlay = $DebugOverlay
@onready var day_cycle: DayCycle = $DayCycle
@onready var post_fx: CanvasLayer = $PostFx
@onready var debug_panel: DebugPanel = $DebugPanel
@onready var sandbox_input: SandboxInput = $SandboxInput
@onready var spawn_points: SpawnPoints = $SpawnPoints
@onready var nest_director: NestDirector = $NestDirector
@onready var front_director: FrontDirector = $FrontDirector
@onready var den_director: DenDirector = $DenDirector
@onready var bot_player: BotPlayer = $BotPlayer
@onready var map_overlays: MapOverlays = $MapOverlays

var _paused: bool = true
var _menu_open: bool = false # The pause menu holds the game still without touching _paused.
var _speed_index: int = 1
var _last_frame_usec: int = 0
# GPU world values before upgrades (upgrades scale these).
## Per-wave tuning readout (shown in the debug overlay, printed to the log as waves end).
var _wave_log: WaveLog = WaveLog.new()
# The world probe (GpuWorld.probe_read): the last result, and the enemy the card follows
# (agent index and seed, -1 = none; the seed tells a reused agent slot from the same enemy).
var _last_probe: ProbeResult
var _followed_seed: int = -1
var _followed_variant: EnemyVariant
var _followed_hp_scale: float = 1.0
# Mouse position in viewport pixels from the last mouse event (the OS cursor can be elsewhere
# in MCP playtests).
var _mouse_screen: Vector2 = Vector2(-1, -1)
## The world probe follows the mouse (hover texts); off, someone else aims it (scenario tests
## reading an enemy's HP).
var probe_by_mouse: bool = true
var _flow: ResourceFlow = ResourceFlow.new()
# The next wave's plan as last forecast (shown again when the debris efficiency changes).
var _forecast: WavePlan
# Real seconds until the HUD's resource row is refreshed again.
var _resources_refresh_left: float = 0.0
## Seconds between supply samples for the wave log (starved turrets, pool, links).
const SUPPLY_SAMPLE_SECONDS: float = 1.0
var _supply_sample_left: float = 0.0
# Debug sandbox tools in use: the paint brush, click-to-spawn, placing spawn points.
var _painting: bool = false
var _click_spawning: bool = false
var _placing_points: bool = false
# A cheat or sandbox tool changed this run, so its kills no longer count for Lifetime.
var _tampered: bool = false
## Where this run's kills count over all runs, and whose milestones make turrets free: the
## Lifetime autoload in the real game. Tests and tools, which put this scene inside their own,
## leave it null or hand in one of their own before the scene enters the tree.
var lifetime: LifetimeProgress
# Agent groups waiting for their spawn point: [variant, hp_scale, at]. One goes out per physics
# tick, since GpuWorld spawns a tick's agents round a single spot.
var _point_spawns: Array[Array] = []
## Where the fighting is (where enemies get hit): GpuWorld reports it, the bot reads it.
var activity: ActivityMap
## Loose rubble and ore lying past the core's pickup (GpuWorld.drops_seen); no fading, each
## count replaces the last.
var drops: ActivityMap
## The world masks (WorldMasks): per-pixel answers for placement, from the GPU about once a
## second.
var masks: WorldMasks
var _fade_pending: float = 0.0
## What the player's activity sends out into the land (nests stream harder, dens grow restless).
var noise: NoiseMap
## Noise made this run by source (shots, rock, building), for calibrating (debug_noise).
var _noise_made: Dictionary[StringName, float] = {}
## Element charges the debug panel's picker gives each turret: enough never to run out.
const DEBUG_ELEMENT_SHOTS: float = 1.0e9

## The element the debug panel's picker gives every turret (ElementCatalog id; NONE = plain).
var _debug_turret_element: int = ElementCatalog.NONE


func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	gpu_world.world_seed = randi()
	_apply_map_setup()
	gpu_world.agent_count = gpu_world.max_agents
	world_sprite.texture = gpu_world.texture
	_fit_camera()

	var core_at: Vector2 = Vector2(gpu_world.world_size, gpu_world.world_size) * 0.5
	activity = ActivityMap.new(gpu_world.world_size)
	drops = ActivityMap.new(gpu_world.world_size, GpuWorld.HEAT_CELL)
	noise = NoiseMap.new(gpu_world.world_size, 16.0, noise_half_life, noise_spread)
	noise.rock_carry = noise_rock_carry
	nest_director.hears_noise = noise_on
	den_director.hears_noise = noise_on
	gpu_world.rock_broken.connect(_on_rock_broken)
	buildings.ammo_delivered.connect(_on_ammo_delivered)
	buildings.building_built.connect(_on_building_built_noise)
	nest_director.rates_changed.connect(wave_director.set_nest_rates)
	wave_director.stream_site_chosen.connect(_on_stream_site_chosen)
	den_director.den_stirring.connect(_on_den_stirring)
	gpu_world.enemies_hit.connect(_on_enemies_hit)
	buildings.setup(run_state, core_at, gpu_world.core_radius, gpu_world.max_turrets)
	player_actions.setup(run_state, buildings, gpu_world.world_size)
	build_controller.setup(run_state, buildings, player_actions, gpu_world.world_size)
	bot_player.setup(run_state, buildings, player_actions, core_at, gpu_world.world_size, gpu_world.clear_radius)
	bot_player.activity = activity
	bot_player.drops = drops
	gpu_world.drops_seen.connect(_on_drops_seen)
	gpu_world.sight_read.connect(bot_player.set_visibility) # The real picture, also with fog off.
	gpu_world.sight_read.connect(_tell_dens)
	gpu_world.link_range = buildings.link_range
	gpu_world.tick_stats.connect(_on_tick_stats)
	gpu_world.boss_ended.connect(_on_boss_ended)
	day_cycle.light_changed.connect(gpu_world.set_light)
	# The core in the player's color (Settings); changes show at once.
	gpu_world.core_color = Preferences.core_color
	Preferences.core_color_changed.connect(func(color: Color) -> void: gpu_world.core_color = color)
	debug_panel.setting_changed.connect(_on_debug_setting)
	debug_panel.cheat_pressed.connect(_on_debug_cheat)
	_watch_for_cheats()
	debug_panel.map_tools.new_map_requested.connect(_on_new_map)
	debug_panel.map_tools.paint_changed.connect(_on_paint_changed)
	debug_panel.map_tools.map_save_requested.connect(_on_map_save)
	debug_panel.map_tools.map_load_requested.connect(_on_map_load)
	gpu_world.map_saved.connect(_on_map_saved)
	debug_panel.spawn_tools.hp_scale_for = func(level: int) -> float: return wave_director.plan_for(level).hp_scale
	debug_panel.spawn_tools.sandbox_changed.connect(wave_director.set_sandbox)
	debug_panel.spawn_tools.stream_changed.connect(wave_director.set_stream)
	debug_panel.spawn_tools.surge_requested.connect(wave_director.surge_now)
	debug_panel.spawn_tools.spawn_requested.connect(_on_spawn_requested)
	debug_panel.spawn_tools.horde_spawn_requested.connect(_on_horde_spawn_requested)
	debug_panel.spawn_tools.click_spawn_changed.connect(_on_click_spawn_changed)
	debug_panel.spawn_tools.points_tool_changed.connect(_on_points_tool_changed)
	debug_panel.spawn_tools.clear_points_requested.connect(spawn_points.clear)
	spawn_points.changed.connect(debug_panel.spawn_tools.show_point_count)
	sandbox_input.point_clicked.connect(_on_point_clicked)
	debug_panel.spawn_tools.kill_all_requested.connect(gpu_world.kill_all)
	sandbox_input.painted.connect(gpu_world.paint)
	sandbox_input.spawn_clicked.connect(_on_spawn_clicked)
	buildings.building_built.connect(gpu_world.set_turret)
	# After set_turret: it would drop an element written before it.
	buildings.building_built.connect(_on_building_built_element)
	buildings.building_built.connect(_on_building_built_vent)
	buildings.building_removed.connect(gpu_world.clear_turret)
	buildings.building_ruined.connect(_on_building_ruined_vent)
	buildings.ammo_delivered.connect(gpu_world.add_ammo)
	buildings.element_delivered.connect(gpu_world.add_element_shots)
	buildings.element_changed.connect(gpu_world.set_turret_element)
	hud.set_buildings(buildings)
	hud.set_core_position(core_at)
	hud.setup_waves(_wave_log, wave_director.plan_for)
	hud.set_world(gpu_world.texture, gpu_world.world_size)
	hud.quickbar_changed.connect(build_controller.set_slot_tools)
	build_controller.set_slot_tools(hud.quickbar_tools())
	hud.locate_requested.connect(_look_at)
	hud.upgrade_drawer.setup(run_state)
	hud.upgrade_drawer.buy_pressed.connect(_on_buy_pressed)
	hud.tech_window.buy_pressed.connect(player_actions.buy_tech)
	run_state.upgrade_changed.connect(_on_upgrade_changed)
	# The core picks up every pile in the hollow, the safe zone (user 2026-12-15; the Collect
	# radius upgrade is gone).
	gpu_world.collect_radius = maxf(gpu_world.collect_radius, gpu_world.clear_radius)
	gpu_world.ammo_read.connect(buildings.set_ammo_levels)
	gpu_world.dark_read.connect(buildings.set_dark)
	gpu_world.element_shots_read.connect(buildings.set_element_shots)
	build_controller.selection_changed.connect(hud.show_selection)
	build_controller.hover_changed.connect(hud.show_hover)
	build_controller.placement_changed.connect(hud.show_placement)
	build_controller.ground_clicked.connect(_on_ground_clicked)
	gpu_world.probe_read.connect(_on_probe_read)
	hud.enemy_card_closed.connect(_stop_following)
	build_controller.preview_changed.connect(gpu_world.set_preview)
	gpu_world.visibility_read.connect(player_actions.set_visibility)
	# The world masks (one byte of answers per pixel, worked out on the GPU): one object, kept
	# current here, read by whoever checks placement.
	masks = WorldMasks.new(gpu_world.world_size)
	gpu_world.masks_read.connect(masks.update)
	player_actions.set_masks(masks)
	buildings.set_masks(masks)
	bot_player.set_masks(masks)
	buildings.set_world_size(gpu_world.world_size)
	player_actions.wall_painted.connect(_on_wall_painted)
	player_actions.stone_marked.connect(gpu_world.mark)
	build_controller.tool_changed.connect(hud.select_tool)
	hud.tool_selected.connect(build_controller.select_tool)
	_setup_overlays()
	run_state.resource_flowed.connect(_flow.record)
	var inspector: Inspector = hud.inspector
	inspector.overdrive_toggled.connect(player_actions.toggle_overdrive)
	inspector.element_chosen.connect(player_actions.set_refinery_element)
	inspector.relocate_pressed.connect(build_controller.start_relocate)
	inspector.sell_pressed.connect(build_controller.sell_selected)
	inspector.narrow_pressed.connect(build_controller.narrow_selection)
	inspector.close_pressed.connect(build_controller.clear_selection)
	run_state.resource_changed.connect(_wave_log.observe_resource)
	run_state.resource_flowed.connect(_wave_log.observe_flow)
	buildings.ammo_sent.connect(_wave_log.add_ammo)
	buildings.repaired.connect(gpu_world.add_repair)
	buildings.repair_sent.connect(_wave_log.add_repair)
	buildings.building_ruined.connect(_wave_log.add_ruin)
	run_state.core_hp_changed.connect(hud.set_core_hp)
	run_state.core_destroyed.connect(_on_core_destroyed)
	wave_director.break_started.connect(_on_break_started)
	wave_director.forecast_changed.connect(_on_forecast_changed)
	wave_director.wave_started.connect(_on_wave_started)
	wave_director.spawn_requested.connect(gpu_world.queue_spawns)
	wave_director.surge_warned.connect(_on_surge_warned)
	wave_director.surge_started.connect(_on_surge_started)
	wave_director.rest_started.connect(_on_rest_started)
	nest_director.center = core_at
	if _has_fronts():
		_connect_fronts(core_at)
	else:
		_connect_nests()
	gpu_world.structures_open.connect(den_director.set_open)
	gpu_world.structures_reported.connect(den_director.report)
	gpu_world.structures_hit.connect(den_director.on_hit)
	den_director.waves = wave_director # Hordes bring only what their wave allows.
	den_director.den_requested.connect(gpu_world.place_den)
	den_director.den_state_changed.connect(gpu_world.set_den_state)
	den_director.horde_loaded.connect(gpu_world.set_den_horde)
	den_director.horde_spawn_requested.connect(gpu_world.queue_den_spawns)
	den_director.den_woke.connect(_on_den_woke)
	den_director.boss_released.connect(gpu_world.release_den_boss)
	den_director.boss_released.connect(_on_den_boss_released)
	gpu_world.essence_collected.connect(_on_essence_collected)
	buildings.building_built.connect(den_director.on_building_built)
	buildings.building_removed.connect(den_director.on_building_removed)
	wave_director.enemies_remaining_changed.connect(hud.set_enemies)
	gpu_world.gpu_time_measured.connect(debug_overlay.set_gpu_ms)
	debug_overlay.max_fps_changed.connect(_on_max_fps_changed)
	_on_max_fps_changed(debug_overlay.max_fps())
	debug_overlay.hide()

	hud.play_pause_pressed.connect(_toggle_pause)
	hud.speed_step_pressed.connect(_step_speed)
	hud.next_wave_pressed.connect(wave_director.skip_break)
	hud.progress_reset_confirmed.connect(_on_progress_reset_confirmed)
	hud.pause_menu_toggled.connect(_on_pause_menu_toggled)
	hud.restart_confirmed.connect(get_tree().reload_current_scene)
	hud.quit_confirmed.connect(get_tree().quit)

	run_state.reset()
	_setup_lifetime()
	var skipped: int = 0
	if lifetime != null:
		skipped = TechCatalog.waves_skipped(lifetime.tech_level(TechCatalog.Track.START))
	# The surface and the caves have no waves: enemies stream in all the time.
	var streams: bool = gpu_world.terrain.caves or gpu_world.terrain.surface_biomes
	wave_director.fronts = _has_fronts()
	wave_director.start(MapSetup.run_seed, skipped, streams)
	_give_head_start(skipped)
	if gpu_world.terrain.caves:
		# The closed underground world has no outer land to send waves from: enemies stream out
		# of the nests the player has opened, and only once one is open.
		wave_director.sources_only = true
		bot_player.caves = true # The bot digs out to burrows and dens instead of walking to them.
	elif gpu_world.terrain.surface_biomes:
		# The surface world (DESIGN.md "Enemy flow"): enemies enter at the fronts on the map's
		# edge, from the start; dens sleep until the player wakes them. No nests until #84.
		wave_director.sources_only = true
	if _has_fronts():
		front_director.start(wave_director.run_seed)
	else:
		nest_director.start(wave_director.run_seed)
	var first: WavePlan = wave_director.plan_for(skipped + 1)
	den_director.set_wave(first.wave, first.hp_scale, wave_director.curve_count(first.wave))
	den_director.start(wave_director.run_seed)
	_apply_time()


# Surface runs: enemies enter at fronts on the map's edge instead of coming out of nests.
func _has_fronts() -> bool:
	return gpu_world.terrain.surface_biomes and not gpu_world.terrain.caves


func _connect_fronts(core_at: Vector2) -> void:
	front_director.center = core_at
	front_director.flow_wanted.connect(gpu_world.request_flow_read)
	gpu_world.flow_read.connect(func(dist: PackedFloat32Array) -> void:
		front_director.read_flow(dist, gpu_world.flow_size(), gpu_world.cell_px))
	front_director.front_requested.connect(gpu_world.place_front)
	front_director.sources_changed.connect(wave_director.set_nests)
	front_director.fronts_found.connect(_on_fronts_found)
	gpu_world.structures_open.connect(front_director.set_open)


func _connect_nests() -> void:
	nest_director.nest_requested.connect(gpu_world.place_nest)
	nest_director.sources_changed.connect(wave_director.set_nests)
	nest_director.sources_changed.connect(bot_player.set_open_nests) # Dig out while all are sealed.
	gpu_world.structures_open.connect(nest_director.set_open)
	nest_director.nests_changed.connect(_on_nests_changed)
	nest_director.nest_destroyed.connect(_on_nest_destroyed)
	gpu_world.structures_reported.connect(nest_director.report)


func _exit_tree() -> void:
	Engine.time_scale = 1.0 # Don't leave the next scene paused.


func _process(delta: float) -> void:
	_flow.advance(delta) # Game time: rates are per game second, and nothing flows while paused.
	_fade_pending += delta
	if _fade_pending >= 0.5: # Heat fades in game time, a few times a second (cheap enough).
		activity.fade(_fade_pending)
		_step_noise(_fade_pending)
		_fade_pending = 0.0
	# The camera pans in real time, so it still moves while the game is paused or slowed.
	var now: int = Time.get_ticks_usec()
	var frame_usec: int = now - _last_frame_usec if _last_frame_usec > 0 else 0
	var real_delta: float = minf(frame_usec / 1000000.0, 0.1)
	_last_frame_usec = now
	_log_spike(frame_usec)
	var pan: Vector2 = Input.get_vector("pan_left", "pan_right", "pan_up", "pan_down")
	if _menu_open:
		pan = Vector2.ZERO # Arrow keys move through the menu instead.
	camera.position += pan * pan_speed * real_delta / camera.zoom.x
	var view: Vector2 = get_viewport_rect().size / camera.zoom
	hud.show_view(Rect2(camera.get_screen_center_position() - view * 0.5, view))
	_update_probe()
	_resources_refresh_left -= real_delta
	if _resources_refresh_left <= 0.0:
		_resources_refresh_left = RESOURCES_REFRESH
		_show_resources()


# Prints a frame that took longer than spike_ms (real time), with the CPU parts that cost the
# most in it (FrameCosts). A long frame with little CPU time in our parts points at the GPU, a
# readback or the engine.
func _log_spike(frame_usec: int) -> void:
	var costs: Dictionary[StringName, int] = FrameCosts.take()
	if spike_ms <= 0.0 or frame_usec < spike_ms * 1000.0 or wave_director.wave == 0:
		return
	print("Spike %.0f ms at W%d (%d enemies, %d buildings): %s" % [frame_usec / 1000.0, wave_director.wave,
		wave_director.alive(), buildings.layout.count(), FrameCosts.describe(costs)])


# Hands the HUD each resource's amount, cap, flows and limits.
func _show_resources() -> void:
	for resource: int in ResourceCatalog.count():
		var cap: int = run_state.capacity_of(resource)
		var limits: PackedStringArray = []
		match resource:
			ResourceCatalog.POWER:
				limits.append("Makes up to %s/s (core and %d generators)" % [_num(buildings.power_rate()), buildings.generator_count()])
				limits.append("Builds up to %s/s (each site itself, plus the core and transmitters in reach)" % _num(buildings.build_rate()))
				limits.append("Each turret refills up to %s/s" % _num(buildings.turret_refill_rate()))
				if buildings.overdrive:
					limits.append("Overdrive on")
			ResourceCatalog.RUBBLE:
				if buildings.overdrive:
					limits.append("Overdrive burns up to %s/s" % _num(buildings.power_rate() * buildings.rubble_cost_per_power()))
				if buildings.extract_rate() > 0.0:
					limits.append("Extractors make %s/s" % _num(buildings.extract_rate()))
				limits.append("Kills drop %d%% of their rubble (Debris efficiency)" % roundi(gpu_world.salvage_scale * 100.0))
			ResourceCatalog.ESSENCE:
				limits.append("Earned by destroying dens (%d on the map); no use yet" % [
					den_director.count()])
		if UpgradeCatalog.storage_track(resource) >= 0:
			limits.append("Stores up to %d (Storage upgrades)" % cap)
		hud.show_resource(resource, run_state.amount_of(resource), cap, _flow.sources(resource),
			_flow.net(resource), _flow.trend(resource), limits)
	hud.show_tool_cost(BuildingCatalog.GENERATOR, buildings.placement_cost(BuildingCatalog.GENERATOR))


## Developer tools (the debug panel with cheats, map and spawn tools; the bot; the noise overlay)
## work in the editor and in builds exported with the custom feature "dev_tools". Player builds
## leave them out.
static func dev_tools() -> bool:
	return OS.has_feature("editor") or OS.has_feature("dev_tools")


static func _num(value: float) -> String:
	return String.num(value, 1).trim_suffix(".0")


func _input(event: InputEvent) -> void:
	var mouse: InputEventMouse = event as InputEventMouse
	if mouse != null:
		_mouse_screen = mouse.position # Only noted; the event goes on as usual.


# Points the world probe at the cursor while it is over the world (not a panel); off the world
# the hover text goes away at once.
func _update_probe() -> void:
	if not probe_by_mouse:
		return
	var over_world: bool = _mouse_screen.x >= 0.0 and get_viewport().gui_get_hovered_control() == null
	gpu_world.probing = over_world
	var overlay: OverlayLayer = map_overlays.active_layer()
	if over_world:
		gpu_world.probe_at = get_viewport().get_canvas_transform().affine_inverse() * _mouse_screen
		var says: bool = overlay != null and not player_actions.is_hidden(gpu_world.probe_at)
		hud.show_overlay_value(overlay.value_at(gpu_world.probe_at) if says else "")
	else:
		hud.show_world_hover({}, null)
		hud.show_overlay_value("")


# What the probe found: the hover text (a nest, else an enemy, else a horde stack, else a den,
# else the ground) and the card of
# the followed enemy.
func _on_probe_read(result: ProbeResult) -> void:
	_last_probe = result
	if _followed_seed >= 0 and result.follow_asked == gpu_world.probe_follow:
		_show_followed(result.followed)
	if not gpu_world.probing:
		return
	var den: int = den_director.den_at(result.at)
	var nest: int = nest_director.nest_at(result.at, 2.0)
	var black: bool = gpu_world.hide_unexplored
	if black and not result.is_discovered(): # Only what is in sight beside it can still be hovered.
		den = -1
		nest = -1
	if nest >= 0 and (black or result.is_explored()):
		hud.show_world_hover(WorldText.nest(nest_director.activity_of(nest), nest_director.rate_of(nest),
			noise_on),
			UiIcons.symbol(&"nest", 2))
	elif result.hovered != null:
		var variant: EnemyVariant = gpu_world.variant_in_slot(result.hovered.variant_slot)
		hud.show_world_hover(WorldText.enemy(variant, gpu_world.hp_scale_in_slot(result.hovered.variant_slot),
			result.hovered.hp, true, result.hovered.statuses), _enemy_icon(variant))
	elif result.stack != null:
		var kind_variant: EnemyVariant = gpu_world.horde_kind_variant(result.stack.kind)
		hud.show_world_hover(WorldText.stack(kind_variant, gpu_world.horde_kind_hp_scale(result.stack.kind),
			result.stack.count, result.stack.wound, result.stack.statuses), _enemy_icon(kind_variant))
	elif den >= 0 and (black or result.is_explored() or den_director.state_of(den) != DenDirector.State.EMPTY):
		var state: DenDirector.State = den_director.state_of(den)
		var left: int = den_director.expected_horde(den) if state == DenDirector.State.ASLEEP else den_director.left_in(den)
		hud.show_world_hover(WorldText.den(state, left, den_director.kinds_in(den), den_director.restless_of(den),
			den_director.stir_at, noise_on), UiIcons.symbol(&"den", 2))
	else:
		hud.show_world_hover(WorldText.ground(result, black), null)


# A click on open ground: on an enemy, open its card and follow it.
func _on_ground_clicked(at: Vector2) -> void:
	if _last_probe == null or _last_probe.hovered == null:
		return
	var enemy: ProbeResult.Enemy = _last_probe.hovered
	if enemy.position.distance_to(at) > 8.0:
		return # The hover is stale (the cursor moved since).
	_followed_seed = enemy.agent_seed
	_followed_variant = gpu_world.variant_in_slot(enemy.variant_slot)
	_followed_hp_scale = gpu_world.hp_scale_in_slot(enemy.variant_slot)
	gpu_world.probe_follow = enemy.index
	_show_followed(enemy)


# Refreshes the card from the followed enemy as the probe saw it; once it is dead (or its
# agent slot holds a new enemy) the card says so and following stops.
func _show_followed(enemy: ProbeResult.Enemy) -> void:
	var alive: bool = enemy != null and enemy.is_alive() and enemy.agent_seed == _followed_seed
	var variant: EnemyVariant = _followed_variant
	var max_hp: float = variant.max_hp(_followed_hp_scale) if variant != null else 0.0
	var description: String = variant.description() if variant != null else ""
	hud.show_enemy_card(WorldText.enemy(variant, _followed_hp_scale, enemy.hp if alive else 0.0, alive,
		enemy.statuses if alive else 0),
		_enemy_icon(variant), enemy.hp if alive else 0.0, max_hp, description)
	if not alive:
		gpu_world.probe_follow = -1
		_followed_seed = -1


func _stop_following() -> void:
	gpu_world.probe_follow = -1
	_followed_seed = -1


static func _enemy_icon(variant: EnemyVariant) -> Texture2D:
	if variant == null:
		return UiIcons.missing(2)
	return UiIcons.enemy(mini(variant.size, 9), variant.color(), 11, 2)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("zoom_in"):
		if not _mouse_over_ui(event):
			camera.zoom = (camera.zoom * zoom_step).clampf(min_zoom, max_zoom)
	elif event.is_action_pressed("zoom_out"):
		if not _mouse_over_ui(event):
			camera.zoom = (camera.zoom / zoom_step).clampf(min_zoom, max_zoom)
	elif event.is_action_pressed("time_play_pause"):
		_toggle_pause()
	elif event.is_action_pressed("time_slower"):
		_step_speed(-1)
	elif event.is_action_pressed("time_faster"):
		_step_speed(1)
	elif event.is_action_pressed("toggle_upgrades"):
		hud.toggle_upgrades()
	elif event.is_action_pressed("toggle_tech"):
		hud.toggle_tech()
	elif event.is_action_pressed("toggle_settings"):
		hud.toggle_settings()
	elif event.is_action_pressed("cancel") and not event is InputEventMouseButton:
		hud.open_pause_menu() # Windows, drawers and the build tools took Esc first if they had a use for it.
	elif event.is_action_pressed("toggle_build_catalog"):
		hud.toggle_build_catalog()
	elif event.is_action_pressed("toggle_resources"):
		hud.toggle_resources()
	elif event.is_action_pressed("toggle_overlays"):
		hud.toggle_overlays()
	elif event.is_action_pressed("toggle_statistics"):
		hud.toggle_statistics()
	elif event.is_action_pressed("next_wave"):
		wave_director.skip_break()
	elif event.is_action_pressed("restart"):
		get_tree().reload_current_scene()
	elif event.is_action_pressed("toggle_debug"):
		debug_overlay.visible = not debug_overlay.visible
	elif not dev_tools():
		return # Player builds stop here: the keys below are developer tools.
	elif event.is_action_pressed("toggle_bot"):
		bot_player.set_active(not bot_player.active)
		if bot_player.active and map_overlays.chosen().is_empty():
			_on_overlay_picked(&"bot") # Its fronts show, as they did before the overlays.
	elif event.is_action_pressed("toggle_lighting"):
		gpu_world.lighting = not gpu_world.lighting
	elif event.is_action_pressed("toggle_post_fx"):
		post_fx.visible = not post_fx.visible
	elif event.is_action_pressed("toggle_debug_panel"):
		debug_panel.show_settings(_debug_settings())
		debug_panel.map_tools.show_map(gpu_world.terrain, gpu_world.world_seed, gpu_world.clear_radius)
		debug_panel.spawn_tools.show_sandbox(wave_director.sandbox)
		debug_panel.spawn_tools.show_stream(wave_director.stream)
		debug_panel.toggle()


# A mouse event over a panel (upgrades, card, debug panel...): a scroll list at its end lets the
# wheel through, and that shouldn't zoom the map. Keys zoom anywhere.
func _mouse_over_ui(event: InputEvent) -> bool:
	return event is InputEventMouse and get_viewport().gui_get_hovered_control() != null


# Current values of the debug panel's switches and time slider.
func _debug_settings() -> Dictionary[StringName, Variant]:
	return {
		&"lighting": gpu_world.lighting,
		&"post_fx": post_fx.visible,
		&"canopies": gpu_world.canopies,
		&"cloud_shadows": gpu_world.cloud_shadows > 0.0,
		&"day_cycle": day_cycle.is_processing(),
		&"fog_of_war": gpu_world.fog_of_war,
		&"hide_unexplored": gpu_world.hide_unexplored,
		&"contours": gpu_world.show_contours,
		&"flow_view": gpu_world.show_flow,
		&"line_of_sight": gpu_world.line_of_sight,
		&"horde_textured": gpu_world.horde_look == HordeLayer.Look.TEXTURED,
		&"stats_overlay": debug_overlay.visible,
		&"bot": bot_player.active,
		&"bot_profile": BotPlayer.chosen_profile,
		&"time_of_day": day_cycle.time_of_day,
		&"turret_element": _debug_turret_element,
	}


## Whether ground never seen is black ([param on]) or shown dim. Black, the UI says nothing about
## it either (#50): placement, hover texts, overlays, wake circles and alert positions.
func set_undiscovered_black(on: bool) -> void:
	gpu_world.hide_unexplored = on
	player_actions.undiscovered_black = on
	var memory: Texture2D = gpu_world.memory_texture if on else null
	map_overlays.hide_undiscovered(memory, gpu_world.world_size)
	hud.hide_undiscovered(memory)


func _on_debug_setting(setting: StringName, value: Variant) -> void:
	match setting:
		&"lighting":
			gpu_world.lighting = value
		&"post_fx":
			post_fx.visible = value
		&"canopies":
			gpu_world.canopies = value
		&"cloud_shadows":
			gpu_world.cloud_shadows = CLOUD_SHADOWS if value else 0.0
		&"day_cycle":
			day_cycle.set_process(value)
		&"fog_of_war":
			gpu_world.fog_of_war = value
		&"hide_unexplored":
			set_undiscovered_black(value)
		&"contours":
			gpu_world.show_contours = value
		&"flow_view":
			gpu_world.show_flow = value
		&"line_of_sight":
			gpu_world.line_of_sight = value
		&"horde_textured":
			gpu_world.horde_look = HordeLayer.Look.TEXTURED if value else HordeLayer.Look.SMOOTH
		&"bot":
			bot_player.set_active(value)
		&"bot_profile":
			bot_player.use_profile(value)
		&"stats_overlay":
			debug_overlay.visible = value
		&"turret_element":
			_debug_turret_element = value
			for slot: int in buildings.layout.slots():
				if BuildingCatalog.is_turret(buildings.layout.kind_of(slot)):
					gpu_world.set_turret_element(slot, value)
					if value != ElementCatalog.NONE:
						gpu_world.add_element_shots(slot, DEBUG_ELEMENT_SHOTS)
		&"time_of_day":
			day_cycle.time_of_day = value
			# Show the new light at once, even while paused or with the cycle stopped.
			gpu_world.set_light(day_cycle.light_direction(value), day_cycle.light_color(value),
				day_cycle.ambient(value), day_cycle.glow(value), day_cycle.night_share(value))


func _on_debug_cheat(cheat: StringName) -> void:
	match cheat:
		&"add_rubble":
			run_state.add(ResourceCatalog.RUBBLE, 1000)
		&"add_ore":
			run_state.add(ResourceCatalog.ORE, 200)
		&"heal_core":
			run_state.heal_core()
		&"next_wave":
			wave_director.skip_break()
		&"unlock_all":
			run_state.unlock_all()


# The map picked in the debug map builder (MapSetup outlives the scene reload a new map
# needs): a saved map, or generator settings, seed and hollow radius. A fixed seed is used
# once, so restarting (R) rolls a new map with the same settings; a saved map stays loaded
# until a new map is picked.
func _apply_map_setup() -> void:
	if not MapSetup.map_path.is_empty():
		var saved: Dictionary = MapFile.read(MapSetup.map_path)
		var info: Dictionary = saved.get("meta", {})
		if saved.is_empty() or info.get("size", 0) != gpu_world.world_size:
			push_warning("Saved map %s couldn't be loaded" % MapSetup.map_path)
			MapSetup.map_path = ""
		else:
			gpu_world.terrain = MapFile.dict_to_terrain(info["terrain"])
			gpu_world.world_seed = info["seed"]
			_set_hollow(info["hollow"])
			gpu_world.load_world(saved["world"], saved["heights"], saved["biome"], saved["deco"])
			return
	if MapSetup.terrain != null:
		gpu_world.terrain = MapSetup.terrain.duplicate()
	if MapSetup.map_seed >= 0:
		gpu_world.world_seed = MapSetup.map_seed
		MapSetup.map_seed = -1
	if MapSetup.hollow > 0.0:
		_set_hollow(MapSetup.hollow)


# The hollow around the core; the core always sees a little past its rim.
func _set_hollow(radius: float) -> void:
	gpu_world.clear_radius = radius
	gpu_world.core_sight = maxf(gpu_world.core_sight, radius + 13.0)


func _on_new_map(terrain: TerrainSettings, map_seed: int, hollow: float) -> void:
	MapSetup.clear()
	MapSetup.terrain = terrain
	MapSetup.map_seed = map_seed
	MapSetup.hollow = hollow
	get_tree().reload_current_scene()


func _on_map_save(path: String) -> void:
	gpu_world.save_map(path, MapFile.meta(gpu_world.terrain, gpu_world.world_seed, gpu_world.clear_radius, gpu_world.world_size))


func _on_map_saved(path: String, ok: bool) -> void:
	debug_panel.map_tools.show_status("Saved %s." % path.get_file().get_basename() if ok else "Couldn't save %s." % path)


func _on_map_load(path: String) -> void:
	MapSetup.clear()
	MapSetup.map_path = path
	get_tree().reload_current_scene()


func _on_paint_changed(on: bool, paint_material: int, radius: int) -> void:
	_painting = on
	sandbox_input.paint_material = paint_material
	sandbox_input.erase_material = PixelMaterial.EMPTY | MapTools.FORCE
	sandbox_input.radius = radius
	_update_sandbox_tool()


func _on_click_spawn_changed(on: bool) -> void:
	_click_spawning = on
	_update_sandbox_tool()


# The brush wins over click-to-spawn when both are on; with neither, clicks build as usual.
func _update_sandbox_tool() -> void:
	if _painting:
		sandbox_input.tool = SandboxInput.Tool.PAINT
	elif _click_spawning:
		sandbox_input.tool = SandboxInput.Tool.SPAWN
	elif _placing_points:
		sandbox_input.tool = SandboxInput.Tool.POINTS
	else:
		sandbox_input.tool = SandboxInput.Tool.NONE


func _on_points_tool_changed(on: bool) -> void:
	_placing_points = on
	_update_sandbox_tool()


func _on_point_clicked(at: Vector2, add: bool) -> void:
	if add:
		spawn_points.add(at)
	else:
		spawn_points.remove_near(at)


func _on_spawn_requested(variant: EnemyVariant, level: int, where: int) -> void:
	var hp_scale: float = wave_director.plan_for(level).hp_scale
	if where == SpawnTools.WHERE_POINTS:
		for at: Vector2 in spawn_points.points:
			_point_spawns.append([variant, hp_scale, at])
		return
	gpu_world.spawn_custom(variant, hp_scale, variant.count, SpawnTools.spawn_mode(where), Vector2.ZERO)


func _physics_process(delta: float) -> void:
	run_state.repair_core(delta)
	_supply_sample_left -= delta
	if _supply_sample_left <= 0.0:
		_supply_sample_left += SUPPLY_SAMPLE_SECONDS
		_wave_log.sample_supply(buildings.ammo_waiting(WaveLog.STARVED_SECONDS), _built_turrets(),
			run_state.amount_of(ResourceCatalog.POWER), run_state.capacity_of(ResourceCatalog.POWER),
			buildings.build_busy(), buildings.build_waiting())
	if not _point_spawns.is_empty():
		var next: Array = _point_spawns.pop_front()
		var variant: EnemyVariant = next[0]
		gpu_world.spawn_custom(variant, next[1], variant.count, GpuWorld.SpawnMode.POINT, next[2])


# Pixel horde spawns (debug): the whole group at each spawn point, else split over every known
# nest and den (open ones first), or at the core's edge of the map when none is placed yet.
func _on_horde_spawn_requested(variant: EnemyVariant, level: int, where: int) -> void:
	var kind: int = _load_horde_kind(variant, level)
	if where == SpawnTools.WHERE_POINTS:
		for at: Vector2 in spawn_points.points:
			gpu_world.spawn_horde(at, variant.count, kind)
		return
	var spots: Array[Vector2] = gpu_world.structure_positions.values()
	if spots.is_empty():
		spots = [Vector2(gpu_world.world_size * 0.5, gpu_world.world_size * 0.15)]
	for spot: Vector2 in spots:
		gpu_world.spawn_horde(spot, ceili(variant.count / float(spots.size())), kind)


# The horde kind [param variant] goes out as, loaded with it at wave [param level]'s toughness
# (until the next wave loads its own).
func _load_horde_kind(variant: EnemyVariant, level: int) -> int:
	var kind: int = HordeLayer.kind_for(variant)
	gpu_world.set_horde_kind(kind, variant, wave_director.plan_for(level).hp_scale)
	return kind


func _on_spawn_clicked(at: Vector2) -> void:
	if debug_panel.spawn_tools.as_horde():
		var group: EnemyVariant = debug_panel.spawn_tools.variant()
		gpu_world.spawn_horde(at, group.count, _load_horde_kind(group, group.level))
		return
	var variant: EnemyVariant = debug_panel.spawn_tools.variant()
	gpu_world.spawn_custom(variant, wave_director.plan_for(variant.level).hp_scale, variant.count, GpuWorld.SpawnMode.POINT, at)


func _fit_camera() -> void:
	var extent: float = gpu_world.world_size
	camera.position = Vector2(extent, extent) * 0.5
	# Start framed on the core's hollow (about three hollow radii tall); zoom out to see more.
	var view: float = minf(gpu_world.clear_radius * 3.0, extent)
	camera.zoom = Vector2.ONE * (get_viewport_rect().size.y / view * 0.8)


func _on_tick_stats(core_damage: int, kills: int, rubble: int, alive: int, ore: int, acid_ate: int) -> void:
	_wave_log.add_acid_ate(acid_ate)
	_wave_log.add_kills(kills)
	_wave_log.add_core_damage(core_damage)
	run_state.earn(ResourceCatalog.RUBBLE, rubble, "Core pickup")
	if ore > 0:
		run_state.earn(ResourceCatalog.ORE, ore, "Core pickup")
	run_state.damage_core(core_damage)
	wave_director.report_alive(alive)
	wave_director.add_kills(kills)
	if counts_for_lifetime():
		lifetime.add_kills(kills)
	wave_director.boss_alive = gpu_world.wave_boss_alive()
	debug_overlay.set_info(alive, gpu_world.turret_count, gpu_world.world_size, "-", 0)


## Whether this run's kills go to the player's lifetime totals: only in the real game (see
## [member lifetime]), and until a cheat or sandbox tool is used.
func counts_for_lifetime() -> bool:
	return not _tampered and lifetime != null


# Turrets whose milestone is reached are free from the start and the tech tree's levels apply; the
# HUD follows the totals.
func _setup_lifetime() -> void:
	if lifetime == null and get_tree().current_scene == self:
		lifetime = Lifetime
	if lifetime == null:
		return
	for kind: int in MilestoneCatalog.turrets_at(lifetime.worth):
		run_state.unlock(kind)
	lifetime.totals_changed.connect(_show_lifetime.unbind(2))
	lifetime.multiplier_changed.connect(_show_lifetime.unbind(2))
	lifetime.milestone_reached.connect(_on_milestone_reached)
	lifetime.tech_changed.connect(_on_tech_changed)
	player_actions.set_lifetime(lifetime)
	hud.setup_tech(lifetime)
	for track: TechCatalog.Track in TechCatalog.Track.values():
		_on_tech_changed(track, lifetime.tech_level(track))


# A tech level works at once: Damage on every turret, Economy on all income. Worth is the
# lifetime's own multiplier, and Head start waits for the next run.
func _on_tech_changed(track: TechCatalog.Track, level: int) -> void:
	match track:
		TechCatalog.Track.DAMAGE:
			buildings.tech_damage_level = level
			for kind: int in BuildingCatalog.TURRET_KINDS:
				gpu_world.turret_damage_scale[kind] = buildings.combat_scales(kind).x
		TechCatalog.Track.ECONOMY:
			var income: float = TechCatalog.scale(track, level)
			run_state.income_scale = income
			buildings.income_scale = income
	_show_lifetime()


# What killing every enemy of the [param skipped] waves would have dropped, picked up.
func _give_head_start(skipped: int) -> void:
	var rubble: float = 0.0
	var ore: float = 0.0
	for number: int in range(1, skipped + 1):
		var plan: WavePlan = wave_director.plan_for(number)
		rubble += plan.total_salvage() * gpu_world.salvage_scale
		ore += plan.expected_ore(gpu_world.ore_drop_scale)
	run_state.grant_head_start(ResourceCatalog.RUBBLE, roundi(rubble * run_state.income_scale))
	run_state.grant_head_start(ResourceCatalog.ORE, roundi(ore * run_state.income_scale))


func _show_lifetime() -> void:
	if lifetime != null:
		hud.show_lifetime(lifetime.kills, lifetime.worth, lifetime.total_multiplier(), counts_for_lifetime())
		hud.show_tech_points(lifetime.points(), lifetime.affordable_tech())


func _on_milestone_reached(milestone: MilestoneCatalog.Milestone) -> void:
	if milestone.turret >= 0:
		run_state.unlock(milestone.turret) # At once, not only from the next run.
	hud.show_milestone(milestone)


# The run goes too: its turrets, tech and head start came from the old progress.
func _on_progress_reset_confirmed() -> void:
	if lifetime == null or not lifetime.reset():
		hud.show_alert("Your progress couldn't be reset.")
		return
	get_tree().reload_current_scene()


func _tamper() -> void:
	_tampered = true
	_show_lifetime()


# Cheats and sandbox tools that make kills easier or enemies out of nothing end the run's count.
# Skipping to the next wave is a normal player action, and looks, the bot and map settings are fine.
func _watch_for_cheats() -> void:
	debug_panel.cheat_pressed.connect(func(cheat: StringName) -> void:
		if cheat != &"next_wave":
			_tamper())
	debug_panel.setting_changed.connect(func(setting: StringName, _value: Variant) -> void:
		if setting == &"turret_element" or setting == &"line_of_sight":
			_tamper())
	var tools: SpawnTools = debug_panel.spawn_tools
	tools.sandbox_changed.connect(_tamper.unbind(1))
	tools.surge_requested.connect(_tamper)
	tools.spawn_requested.connect(_tamper.unbind(3))
	tools.horde_spawn_requested.connect(_tamper.unbind(3))
	tools.kill_all_requested.connect(_tamper)
	sandbox_input.painted.connect(_tamper.unbind(3))
	sandbox_input.spawn_clicked.connect(_tamper.unbind(1))


# Once a second (with the fog picture): the bot keeps clear of sleeping dens, and placement
# ghosts show the wake circles of dens near them. Both know where every sleeping den is, seen or
# not: fair, since every sleeping den twinkles through fog for the player (agents.glsl
# draw_den_twinkle).
func _tell_dens(_data: PackedByteArray) -> void:
	var dens: Array[Vector2] = den_director.sleeping_dens()
	bot_player.set_dens(dens, den_director.wake_radius)
	bot_player.set_standing_dens(den_director.standing_dens())
	# The player's wake circles and warnings only show dens on ground they may know about.
	build_controller.set_dens(dens.filter(func(at: Vector2) -> bool: return not player_actions.is_hidden(at)),
		den_director.wake_radius)


func _on_drops_seen(seen: Dictionary[Vector2, float]) -> void:
	drops.clear()
	for at: Vector2 in seen:
		drops.add(at, seen[at])


func _on_enemies_hit(heat: Dictionary[Vector2, float]) -> void:
	for at: Vector2 in heat:
		activity.add(at, heat[at] * heat_per_damage)


func _on_forecast_changed(plan: WavePlan) -> void:
	_forecast = plan
	hud.show_forecast(plan, gpu_world.salvage_scale)


func _on_buy_pressed(track: int) -> void:
	player_actions.buy_upgrade(track)


# Hands an upgrade's new level to whoever it concerns: Buildings (power, build rates, refill, links, stores),
# the GPU world (pickup pace and stores, turret damage, fire
# rate and range) and the HUD (locked turret buttons).
func _on_upgrade_changed(track: int, level: int) -> void:
	buildings.apply_upgrade(track, level)
	var value: float = UpgradeCatalog.scale(track, level)
	match track:
		UpgradeCatalog.LINK_RANGE:
			gpu_world.link_range = buildings.network.link_range
		UpgradeCatalog.SIGHT_RANGE:
			gpu_world.sight_scale = value
		UpgradeCatalog.MAST_HEIGHT:
			gpu_world.eye_bonus = UpgradeCatalog.bonus(track, level)
		UpgradeCatalog.STORE_SIZE:
			gpu_world.store_scale = value
		UpgradeCatalog.MAGAZINE_SIZE:
			gpu_world.magazine_scale = value
		UpgradeCatalog.PICKUP_SPEED:
			gpu_world.pickup_speed_scale = value
		UpgradeCatalog.DEBRIS_EFFICIENCY:
			gpu_world.salvage_scale = UpgradeCatalog.debris_efficiency(level)
			if _forecast != null:
				hud.show_forecast(_forecast, gpu_world.salvage_scale)
	var kind: int = UpgradeCatalog.kind_of(track)
	if UpgradeCatalog.is_unlock(track):
		hud.set_tool_locked(kind, level == 0)
	elif kind >= 0:
		match track - UpgradeCatalog.combat_track(kind, UpgradeCatalog.Stat.DAMAGE):
			UpgradeCatalog.Stat.DAMAGE:
				gpu_world.turret_damage_scale[kind] = buildings.combat_scales(kind).x # With the tech tree's.
			UpgradeCatalog.Stat.FIRE_RATE:
				gpu_world.turret_rate_scale[kind] = value
			UpgradeCatalog.Stat.RANGE:
				gpu_world.turret_range_scale[kind] = value


func _on_wall_painted(cell: Vector2i) -> void:
	gpu_world.paint(cell, 1, PixelMaterial.WALL)


func _on_wave_started(plan: WavePlan) -> void:
	_finish_wave_record() # Stream mode has no breaks: a level's record closes when the next starts.
	gpu_world.set_variants(plan.variants, plan.hp_scale, plan.wave)
	gpu_world.set_spawn_sites(plan.sites, plan.site_nests)
	nest_director.hp_scale = plan.hp_scale
	if not _has_fronts(): # A new front never opens during a run.
		nest_director.on_wave_started(plan.wave)
	den_director.set_wave(plan.wave, plan.hp_scale, wave_director.curve_count(plan.wave))
	bot_player.set_wave(plan.wave)
	_wave_log.begin(plan) # Before the HUD, so the carousel finds the wave's record.
	hud.show_wave(plan.wave)
	debug_overlay.set_report(_wave_log.recent_lines(REPORT_WAVES))


# Stream mode: surges and rests are announced as alerts.
func _on_surge_warned(seconds: float, count: int, angle: float) -> void:
	var from: String = "" if is_nan(angle) else " from the %s" % WavePlan.direction_name(angle)
	hud.show_alert("A surge is coming%s in %d s: about %d enemies!" % [from, roundi(seconds), count])


# Noise (DESIGN.md "Stream, surges and noise"): spreads and fades in game time; nests and dens
# listen to it; the Noise overlay (NoiseLayer) reads it while shown.
func _step_noise(seconds: float) -> void:
	if not noise_on:
		return
	var cost_start: int = Time.get_ticks_usec()
	noise.update_openness(masks, ceili(noise.size() / 16.0)) # The whole grid every ~8 s (~1 ms a call).
	noise.step(seconds)
	nest_director.listen(noise, seconds)
	den_director.listen(noise, seconds)
	FrameCosts.add(&"noise", cost_start)


# Map overlays (DESIGN.md "Overlays"): the layers, the drawer, and the layer a tool brings.
func _setup_overlays() -> void:
	map_overlays.add_layer(FirepowerLayer.new(buildings, gpu_world.world_size))
	map_overlays.add_layer(PowerLayer.new(buildings, gpu_world.world_size))
	map_overlays.add_layer(RoutesLayer.new(gpu_world))
	map_overlays.add_layer(FightingLayer.new(activity))
	if noise_on:
		map_overlays.add_layer(NoiseLayer.new(noise, noise_overlay_full))
	map_overlays.add_layer(BotLayer.new(bot_player))
	map_overlays.set_palette(OverlayPalette.preset(Preferences.overlay_palette))
	Preferences.overlay_palette_changed.connect(func(preset: int) -> void:
		map_overlays.set_palette(OverlayPalette.preset(preset)))
	hud.setup_overlays(map_overlays.layers(dev_tools()), Preferences.overlay_follows_tool)
	map_overlays.active_changed.connect(hud.show_overlay)
	map_overlays.field_changed.connect(hud.show_overlay_field)
	hud.overlay_picked.connect(_on_overlay_picked)
	hud.overlay_follow_tool_toggled.connect(_on_overlay_follow_tool_toggled)
	build_controller.tool_changed.connect(_show_tool_overlay)
	var kept: OverlayLayer = map_overlays.layer(StringName(Preferences.overlay))
	if kept != null and (dev_tools() or not kept.dev):
		map_overlays.set_chosen(kept.id)
	_show_tool_overlay(build_controller.tool)
	set_undiscovered_black(gpu_world.hide_unexplored)


func _on_overlay_picked(id: StringName) -> void:
	map_overlays.set_chosen(id)
	Preferences.set_overlay(String(id))


func _on_overlay_follow_tool_toggled(on: bool) -> void:
	Preferences.set_overlay_follows_tool(on)
	_show_tool_overlay(build_controller.tool)


## The overlay a tool brings while it is picked (DESIGN.md "Overlays"): turrets bring
## Firepower; every other building (transmitter, generator, ...) brings Build speed.
static func tool_overlay(tool: int) -> StringName:
	if BuildingCatalog.is_turret(tool):
		return &"firepower"
	if tool == BuildController.TOOL_WALL:
		return &"routes" # Walls are what bend the routes.
	if tool >= 0 and tool < BuildingCatalog.COSTS.size():
		return &"power"
	return &""


func _show_tool_overlay(tool: int) -> void:
	map_overlays.set_tool_layer(tool_overlay(tool) if Preferences.overlay_follows_tool else &"")


# A turret loaded with shots makes noise for the shots it will fire (it is refilled as it
# fires). Rock makes its own where it breaks (_on_rock_broken); picking up is quiet.
func _on_ammo_delivered(slot: int, shots: float, _ore: float) -> void:
	var kind: int = buildings.layout.kind_of(slot)
	if shots > 0.0 and kind < noise_per_shot.size():
		_make_noise(&"shots", buildings.layout.position_of(slot), shots * noise_per_shot[kind])


# Rock the player broke (turrets digging and boring, blasts) is the loudest noise.
func _on_rock_broken(cells: Dictionary[Vector2, float]) -> void:
	for at: Vector2 in cells:
		_make_noise(&"rock", at, cells[at] * noise_per_rock)


func _make_noise(source: StringName, at: Vector2, amount: float) -> void:
	if not noise_on:
		return
	noise.add(at, amount)
	_noise_made[source] = _noise_made.get(source, 0.0) + amount


func _on_building_built_noise(_slot: int, at: Vector2, kind: int, _ammo: float, _ore: float, _xp: float,
		_wear: float) -> void:
	_make_noise(&"building", at, BuildingCatalog.COSTS[kind] * noise_per_build_power)


# A finished (or moved) extractor drains the sealed pocket round its vent.
func _on_building_built_vent(slot: int, at: Vector2, kind: int, _ammo: float, _ore: float, _xp: float,
		_wear: float) -> void:
	if kind == BuildingCatalog.EXTRACTOR and buildings.vent_gas_of(slot) != VentSpot.NONE:
		gpu_world.tap_vent(at, buildings.vent_gas_of(slot))


# A wrecked extractor lets out a burst of its vent's gas.
func _on_building_ruined_vent(slot: int) -> void:
	var gas: int = buildings.vent_gas_of(slot)
	if gas != VentSpot.NONE:
		gpu_world.burst_vent(buildings.layout.position_of(slot), gas)


# The debug panel's turret element reaches turrets built after it was picked.
func _on_building_built_element(slot: int, _at: Vector2, kind: int, _ammo: float, _ore: float,
		_xp: float, _wear: float) -> void:
	if _debug_turret_element != ElementCatalog.NONE and BuildingCatalog.is_turret(kind):
		gpu_world.set_turret_element(slot, _debug_turret_element)
		gpu_world.add_element_shots(slot, DEBUG_ELEMENT_SHOTS)


# Stream mode: the next spawns come out of one nest (WaveDirector picks it by its share).
func _on_stream_site_chosen(angle: float, nest: int) -> void:
	gpu_world.set_spawn_sites(PackedFloat32Array([angle]), PackedInt32Array([nest]))


# Where an alert about [param at] may point: nowhere (null) on hidden ground, so the alert tells
# only the direction.
func _alert_spot(at: Vector2) -> Variant:
	return null if player_actions.is_hidden(at) else at


func _on_den_stirring(_index: int, at: Vector2) -> void:
	var direction: String = WavePlan.direction_name((at - nest_director.center).angle())
	hud.show_alert("A den to the %s is stirring: the noise will wake it." % direction)
	hud.raise_alert(&"den", &"den", BuildingInfo.Severity.WARNING, "Den stirring",
		"To the %s: noise is waking it" % direction, _alert_spot(at), den_alert_seconds, true)


func _on_surge_started(count: int) -> void:
	hud.show_alert("Surge! About %d enemies pouring in." % count)
	print("Surge at level %d: %d enemies" % [wave_director.wave, count])


func _on_rest_started(seconds: float) -> void:
	hud.show_alert("The horde falls quiet for %d s." % roundi(seconds))


# The run's fronts are known (before the first unpause): the player sees where to build first.
func _on_fronts_found(fronts: Dictionary[int, Vector2]) -> void:
	var places: Array[Vector2] = []
	var names: PackedStringArray = []
	for slot: int in fronts:
		places.append(fronts[slot])
		var direction: String = WavePlan.direction_name((fronts[slot] - front_director.center).angle())
		names.append(direction)
		hud.raise_alert(StringName("front_%d" % slot), &"alert", BuildingInfo.Severity.WARNING,
			"Enemies from the %s" % direction, "They enter at the map's edge: build your first defenses on this side",
			fronts[slot], front_alert_seconds, true)
		print("Front %d at %s (%s)" % [slot, fronts[slot], direction])
	hud.show_alert("Enemies will come from the %s: build there first" % " and ".join(names)) # Stays while paused.
	hud.show_fronts(places)
	bot_player.set_edge_fronts(places)


# The bot's expedition targets: where each nest stands.
func _on_nests_changed(nests: Dictionary[int, float]) -> void:
	var positions: Dictionary[int, Vector2] = {}
	for slot: int in nests:
		positions[slot] = nest_director.position_of(slot)
	bot_player.set_nests(positions)


func _on_nest_destroyed(_slot: int, _at: Vector2, essence: int) -> void:
	run_state.add(ResourceCatalog.ESSENCE, essence, "Nests")


func _on_den_boss_released(index: int, boss: EnemyVariant, hp_scale: float) -> void:
	var at: Vector2 = den_director.position_of(index)
	var direction: String = WavePlan.direction_name((at - nest_director.center).angle())
	hud.raise_alert(&"den_boss", &"den", BuildingInfo.Severity.DANGER, "Den boss",
		"To the %s: %s, %d HP, carries %d essence" % [direction, boss.display_name(), roundi(boss.max_hp(hp_scale)),
		boss.essence], _alert_spot(at), den_alert_seconds, true)
	print("Den boss out at %s (%s): %s, %d HP, %d essence" % [at, direction, boss.display_name(),
		roundi(boss.max_hp(hp_scale)), boss.essence])


# A boss died or reached the core: the wave log says which, and with how much HP (tuning
# boss_seconds needs to know how close the turrets came).
func _on_boss_ended(slot: int, reached_core: bool, hp_left: float) -> void:
	var boss: EnemyVariant = gpu_world.variant_in_slot(slot)
	if boss == null:
		return
	var max_hp: float = boss.max_hp(gpu_world.hp_scale_in_slot(slot))
	var who: String = "%s W%d boss (%d HP)" % ["den" if boss.from_den else ("big" if boss.big else "medium"),
		boss.level, roundi(max_hp)]
	var note: String = "%s killed" % who
	if reached_core:
		note = "%s reached the core with %d HP (%d%%)" % [who, roundi(hp_left), roundi(100.0 * hp_left / maxf(max_hp, 1.0))]
	_wave_log.add_boss_end(note)
	print("Boss end: %s, at wave %d" % [note, wave_director.wave])


# Transmitters (or the core) picked up essence shards a den boss spilled.
func _on_essence_collected(units: int) -> void:
	run_state.add(ResourceCatalog.ESSENCE, units, "Den bosses")


func _on_den_woke(_index: int, at: Vector2, horde: int) -> void:
	var direction: String = WavePlan.direction_name((at - nest_director.center).angle())
	hud.show_alert("A den woke to the %s: %d enemies pouring out!" % [direction, horde])
	hud.raise_alert(&"den", &"den", BuildingInfo.Severity.DANGER, "Den woke",
		"To the %s: %d enemies" % [direction, horde], _alert_spot(at), den_alert_seconds, true)
	print("Den woke at %s (%s), horde %d" % [at, direction, horde])


# An alert's Locate or an edge arrow: center the camera on a world position.
func _look_at(at: Vector2) -> void:
	camera.position = at


func _on_break_started(seconds: float) -> void:
	hud.show_break(seconds, wave_director.wave + 1)
	_finish_wave_record()


# Closes the current wave's record, logs it and refreshes the overlay's readout.
func _finish_wave_record() -> void:
	var record: WaveLog.Record = _wave_log.current()
	if record == null or record.ended():
		return
	_wave_log.finish(wave_director.elapsed, _built_turrets(), _turret_mix(), buildings.total_dps(),
		wave_director.expected_dps(record.wave))
	print(record.summary())
	print(record.burn_summary())
	if not record.supply_summary().is_empty():
		print(record.supply_summary())
	debug_overlay.set_report(_wave_log.recent_lines(REPORT_WAVES))


## Playtest helper (MCP): everything a playtest check reads, in one call.
## Noise readout for playtests: the loudest cell and the total, each nest's noise, activity and
## rate, each sleeping den's noise and restlessness, the surge clock.
func debug_noise() -> Dictionary:
	var loudest: float = 0.0
	for y: int in noise.size():
		for x: int in noise.size():
			loudest = maxf(loudest, noise.level_at(Vector2(x + 0.5, y + 0.5) * noise.cell))
	var nests: Array = []
	for slot: int in nest_director.placed():
		var at: Vector2 = nest_director.position_of(slot)
		nests.append([slot, roundi(at.distance_to(nest_director.center)), snappedf(noise.level_at(at), 0.01),
			snappedf(nest_director.activity_of(slot), 0.01), snappedf(nest_director.rate_of(slot), 0.01)])
	var dens: Array = []
	for index: int in DenDirector.MAX_DENS:
		var at: Vector2 = den_director.position_of(index)
		if at != Vector2.INF and den_director.state_of(index) == DenDirector.State.ASLEEP:
			dens.append([index, roundi(at.distance_to(nest_director.center)), snappedf(noise.level_at(at), 0.01),
				snappedf(den_director.restless_of(index), 0.01)])
	return {"loudest": snappedf(loudest, 0.1), "total": roundi(noise.total()), "nests": nests, "dens": dens,
		"surge_clock": wave_director.surge_clock(), "level": wave_director.wave,
		"made": _noise_made.keys().map(func(k: StringName) -> String: return "%s %d" % [k, roundi(_noise_made[k])])}


func debug_snapshot() -> Dictionary:
	var built: int = 0
	for kind: int in BuildingCatalog.NAMES.size():
		built += buildings.layout.built_count_of(kind)
	return {
		"rubble": run_state.amount_of(ResourceCatalog.RUBBLE),
		"ore": run_state.amount_of(ResourceCatalog.ORE),
		"power": "%d/%d" % [run_state.amount_of(ResourceCatalog.POWER), run_state.capacity_of(ResourceCatalog.POWER)],
		"power_net": snappedf(_flow.net(ResourceCatalog.POWER), 0.1),
		"rubble_net": snappedf(_flow.net(ResourceCatalog.RUBBLE), 0.1),
		"core": run_state.core_hp,
		"wave": wave_director.wave,
		"phase": wave_director.phase,
		"speed": SPEEDS[_speed_index],
		"paused": _paused,
		"buildings": "%d/%d built" % [built, buildings.layout.count()],
		"turrets": _built_turrets(),
		"waves": _wave_log.recent_lines(2),
		"nests": nest_director.placed(),
		"fronts": front_director.positions(),
		"dens": den_director.count(),
		"essence": run_state.amount_of(ResourceCatalog.ESSENCE),
		"lifetime": "%d kills, worth %.1f%s" % [Lifetime.kills, Lifetime.worth, "" if counts_for_lifetime() else " (not counting)"],
		"tech": "%d points, levels %s" % [Lifetime.points(), TechCatalog.Track.values().map(Lifetime.tech_level)],
	}


# Built turrets per kind.
func _turret_mix() -> Array[int]:
	var mix: Array[int] = []
	for kind: int in BuildingCatalog.TURRET_KINDS:
		mix.append(buildings.layout.built_count_of(kind))
	return mix


func _built_turrets() -> int:
	var count: int = 0
	for kind: int in BuildingCatalog.TURRET_KINDS:
		count += buildings.layout.built_count_of(kind)
	return count


func _on_core_destroyed() -> void:
	gpu_world.paused = true
	buildings.shut_down()
	bot_player.set_physics_process(false) # Stops thinking; stay_on still carries to the restart.
	wave_director.stop()
	_finish_wave_record()
	build_controller.enabled = false
	hud.show_game_over(wave_director.wave)


func _on_pause_menu_toggled(open: bool) -> void:
	_menu_open = open
	_apply_time()


func _toggle_pause() -> void:
	_paused = not _paused
	_apply_time()


## Pauses the game, or runs it at [param speed] (the nearest of SPEEDS). Scenario tests use
## this; the player uses the time module and keys.
func set_time(paused: bool, speed: float = 1.0) -> void:
	_paused = paused
	var nearest: int = 0
	for i: int in SPEEDS.size():
		if absf(SPEEDS[i] - speed) < absf(SPEEDS[nearest] - speed):
			nearest = i
	_speed_index = nearest
	_apply_time()


func _step_speed(direction: int) -> void:
	_speed_index = clampi(_speed_index + direction, 0, SPEEDS.size() - 1)
	_apply_time()


func _apply_time() -> void:
	var stopped: bool = _paused or _menu_open
	Engine.time_scale = 0.0 if stopped else SPEEDS[_speed_index]
	gpu_world.frozen = stopped
	hud.show_time(stopped, SPEEDS[_speed_index])


func _on_max_fps_changed(fps: int) -> void:
	Engine.max_fps = fps
