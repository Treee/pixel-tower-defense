# Main

`game/main.gd` · extends `Node2D`

The playable slice. Only wires the parts together: world, run state, waves, building, HUD, camera and the debug overlay. Also owns game speed: Engine.time_scale scales every delta (waves, packets, the GPU sim's tick count), 0 while paused. A run starts paused so the player can build first.

## Properties

- `@export pan_speed: float = 300.0`
- `@export zoom_step: float = 1.15`
- `@export min_zoom: float = 1.0`
- `@export max_zoom: float = 24.0`
- `@export spike_ms: float = 50.0`: Frames longer than this (real ms) are logged with what cost the most (0 = off).
- `@export heat_per_damage: float = 1.0`: Heat per HP of damage enemies take, on the activity map (the bot's fronts).
- `@export den_alert_seconds: float = 30.0`: How long a den waking stays in the alert strip (real seconds).
- `@export front_alert_seconds: float = 90.0`: How long the alert showing where the enemies come from stays at a run's start (real seconds).
- `@export noise_on: bool = false`: Whether what the player does makes noise that stirs nests and wakes dens. Off as a trial (user, 2026-12-30, DESIGN.md "Enemy flow"): nests stream at their normal rate, dens wake only when hit or built near, and there is no Noise overlay. Set it before the scene starts.
- `@export noise_per_rock: float = 1.0`: Noise (DESIGN.md "Stream, surges and noise"; revised 2026-12-17: rock loud, shots quiet): per rock pixel the player's turrets and blasts break (ore counts double, see ROCK_NOISE_* in common.glslinc); per shot a turret is loaded with, by kind (gun, railgun, mortar, pulse, flame); per build power of a finished building.
- `@export noise_per_shot: PackedFloat32Array = PackedFloat32Array([0.15, 0.6, 0.9, 0.2, 0.08])`
- `@export noise_per_build_power: float = 0.5`
- `@export noise_half_life: float = 90.0`: NoiseMap: seconds to fade to half, and how fast it spreads (see NoiseMap.spread).
- `@export noise_spread: float = 2.0`
- `@export noise_rock_carry: float = 0.05`: How much noise solid rock still carries (0..1 of open ground; NoiseMap.rock_carry).
- `@export noise_overlay_full: float = 40.0`: Noise at which the Noise overlay's cloud reaches its loudest color (NoiseLayer).
- `@onready gpu_world: GpuWorld = $GpuWorld`
- `@onready world_sprite: Sprite2D = $WorldSprite`
- `@onready camera: Camera2D = $Camera`
- `@onready run_state: RunState = $RunState`
- `@onready wave_director: WaveDirector = $WaveDirector`
- `@onready build_controller: BuildController = $BuildController`
- `@onready player_actions: PlayerActions = $PlayerActions`
- `@onready buildings: Buildings = $Buildings`
- `@onready hud: Hud = $Hud`
- `@onready debug_overlay: DebugOverlay = $DebugOverlay`
- `@onready day_cycle: DayCycle = $DayCycle`
- `@onready post_fx: CanvasLayer = $PostFx`
- `@onready debug_panel: DebugPanel = $DebugPanel`
- `@onready sandbox_input: SandboxInput = $SandboxInput`
- `@onready spawn_points: SpawnPoints = $SpawnPoints`
- `@onready nest_director: NestDirector = $NestDirector`
- `@onready front_director: FrontDirector = $FrontDirector`
- `@onready den_director: DenDirector = $DenDirector`
- `@onready bot_player: BotPlayer = $BotPlayer`
- `@onready map_overlays: MapOverlays = $MapOverlays`
- `probe_by_mouse: bool = true`: The world probe follows the mouse (hover texts); off, someone else aims it (scenario tests reading an enemy's HP).
- `lifetime: LifetimeProgress`: Where this run's kills count over all runs, and whose milestones make turrets free: the Lifetime autoload in the real game. Tests and tools, which put this scene inside their own, leave it null or hand in one of their own before the scene enters the tree.
- `activity: ActivityMap`: Where the fighting is (where enemies get hit): GpuWorld reports it, the bot reads it.
- `drops: ActivityMap`: Loose rubble and ore lying past the core's pickup (GpuWorld.drops_seen); no fading, each count replaces the last.
- `masks: WorldMasks`: The world masks (WorldMasks): per-pixel answers for placement, from the GPU about once a second.
- `noise: NoiseMap`: What the player's activity sends out into the land (nests stream harder, dens grow restless).

## Constants

- `SPEEDS: Array[float] = [0.5, 1.0, 2.0, 3.0]`: Game speeds the player steps through.
- `REPORT_WAVES: int = 6`: Waves shown in the debug overlay's tuning readout.
- `RESOURCES_REFRESH: float = 0.25`: Real seconds between refreshes of the HUD's resource row.
- `CLOUD_SHADOWS: float = 0.3`: Cloud shadow strength the debug panel's switch turns back on (GpuWorld.cloud_shadows).
- `SUPPLY_SAMPLE_SECONDS: float = 1.0`: Seconds between supply samples for the wave log (starved turrets, pool, links).
- `DEBUG_ELEMENT_SHOTS: float = 1.0e9`: Element charges the debug panel's picker gives each turret: enough never to run out.

## Methods

- `static dev_tools() -> bool`: Developer tools (the debug panel with cheats, map and spawn tools; the bot; the noise overlay) work in the editor and in builds exported with the custom feature "dev_tools". Player builds leave them out.
- `set_undiscovered_black(on: bool) -> void`: Whether ground never seen is black (*on*) or shown dim. Black, the UI says nothing about it either (#50): placement, hover texts, overlays, wake circles and alert positions.
- `counts_for_lifetime() -> bool`: Whether this run's kills go to the player's lifetime totals: only in the real game (see `lifetime`), and until a cheat or sandbox tool is used.
- `static tool_overlay(tool: int) -> StringName`: The overlay a tool brings while it is picked (DESIGN.md "Overlays"): turrets bring Firepower; every other building (transmitter, generator, ...) brings Build speed.
- `debug_noise() -> Dictionary`: Playtest helper (MCP): everything a playtest check reads, in one call. Noise readout for playtests: the loudest cell and the total, each nest's noise, activity and rate, each sleeping den's noise and restlessness, the surge clock.
- `debug_snapshot() -> Dictionary`
- `set_time(paused: bool, speed: float = 1.0) -> void`: Pauses the game, or runs it at *speed* (the nearest of SPEEDS). Scenario tests use this; the player uses the time module and keys.

## Private methods

`_ready`, `_has_fronts`, `_connect_fronts`, `_connect_nests`, `_exit_tree`, `_process`, `_log_spike`, `_show_resources`, `_num`, `_input`, `_update_probe`, `_on_probe_read`, `_on_ground_clicked`, `_show_followed`, `_stop_following`, `_enemy_icon`, `_unhandled_input`, `_mouse_over_ui`, `_debug_settings`, `_on_debug_setting`, `_on_debug_cheat`, `_apply_map_setup`, `_set_hollow`, `_on_new_map`, `_on_map_save`, `_on_map_saved`, `_on_map_load`, `_on_paint_changed`, `_on_click_spawn_changed`, `_update_sandbox_tool`, `_on_points_tool_changed`, `_on_point_clicked`, `_on_spawn_requested`, `_physics_process`, `_on_horde_spawn_requested`, `_load_horde_kind`, `_on_spawn_clicked`, `_fit_camera`, `_on_tick_stats`, `_setup_lifetime`, `_on_tech_changed`, `_give_head_start`, `_show_lifetime`, `_on_milestone_reached`, `_on_progress_reset_confirmed`, `_tamper`, `_watch_for_cheats`, `_tell_dens`, `_on_drops_seen`, `_on_enemies_hit`, `_on_forecast_changed`, `_on_buy_pressed`, `_on_upgrade_changed`, `_on_wall_painted`, `_on_wave_started`, `_on_surge_warned`, `_step_noise`, `_setup_overlays`, `_on_overlay_picked`, `_on_overlay_follow_tool_toggled`, `_show_tool_overlay`, `_on_ammo_delivered`, `_on_rock_broken`, `_make_noise`, `_on_building_built_noise`, `_on_building_built_vent`, `_on_building_ruined_vent`, `_on_building_built_element`, `_on_stream_site_chosen`, `_alert_spot`, `_on_den_stirring`, `_on_surge_started`, `_on_rest_started`, `_on_fronts_found`, `_on_nests_changed`, `_on_nest_destroyed`, `_on_den_boss_released`, `_on_boss_ended`, `_on_essence_collected`, `_on_den_woke`, `_look_at`, `_on_break_started`, `_finish_wave_record`, `_turret_mix`, `_built_turrets`, `_on_core_destroyed`, `_on_pause_menu_toggled`, `_toggle_pause`, `_step_speed`, `_apply_time`, `_on_max_fps_changed`

## In scenes and resources

- `game/main.tscn` node `.` (Node2D)

## Uses

[ActivityMap](ActivityMap.md), [BotLayer](BotLayer.md), [BotPlayer](BotPlayer.md), [BuildController](BuildController.md), [BuildingCatalog](BuildingCatalog.md), [BuildingInfo](BuildingInfo.md), [Buildings](Buildings.md), [DayCycle](DayCycle.md), [DebugOverlay](DebugOverlay.md), [DebugPanel](DebugPanel.md), [DenDirector](DenDirector.md), [ElementCatalog](ElementCatalog.md), [EnemyVariant](EnemyVariant.md), [FightingLayer](FightingLayer.md), [FirepowerLayer](FirepowerLayer.md), [FrameCosts](FrameCosts.md), [FrontDirector](FrontDirector.md), [GpuWorld](GpuWorld.md), [HordeLayer](HordeLayer.md), [Hud](Hud.md), [Inspector](Inspector.md), [LifetimeProgress](LifetimeProgress.md), [MapFile](MapFile.md), [MapOverlays](MapOverlays.md), [MapSetup](MapSetup.md), [MapTools](MapTools.md), [MilestoneCatalog](MilestoneCatalog.md), [NestDirector](NestDirector.md), [NoiseLayer](NoiseLayer.md), [NoiseMap](NoiseMap.md), [OverlayLayer](OverlayLayer.md), [OverlayPalette](OverlayPalette.md), [PixelMaterial](PixelMaterial.md), [PlayerActions](PlayerActions.md), [PowerLayer](PowerLayer.md), [ProbeResult](ProbeResult.md), [ResourceCatalog](ResourceCatalog.md), [ResourceFlow](ResourceFlow.md), [RoutesLayer](RoutesLayer.md), [RunState](RunState.md), [SandboxInput](SandboxInput.md), [SpawnPoints](SpawnPoints.md), [SpawnTools](SpawnTools.md), [TechCatalog](TechCatalog.md), [TerrainSettings](TerrainSettings.md), [UiIcons](UiIcons.md), [UiPreferences](UiPreferences.md), [UpgradeCatalog](UpgradeCatalog.md), [VentSpot](VentSpot.md), [WaveDirector](WaveDirector.md), [WaveLog](WaveLog.md), [WavePlan](WavePlan.md), [WorldMasks](WorldMasks.md), [WorldText](WorldText.md)

## Used by

[ScaleBase](ScaleBase.md), [unit_scale](unit_scale.md)

## Tested by

[bench_bot_scenarios](bench_bot_scenarios.md), [bench_noise_scenarios](bench_noise_scenarios.md), [bench_pace_scenarios](bench_pace_scenarios.md), [ScenarioTest](ScenarioTest.md), [test_horde_scenarios](test_horde_scenarios.md), [test_lifetime_scenarios](test_lifetime_scenarios.md), [test_overlays](test_overlays.md), [test_pocket_scenarios](test_pocket_scenarios.md), [test_power_scenarios](test_power_scenarios.md), [test_undiscovered_scenarios](test_undiscovered_scenarios.md)
