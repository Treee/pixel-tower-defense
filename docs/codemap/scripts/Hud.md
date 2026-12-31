# Hud

`game/ui/hud.gd` · extends `CanvasLayer`

The run's HUD. The floating modules (FloatingHud: core and resources with the alert strip, the wave carousel, time, hint line, quickbar, bottom right the selection inspector, the drawers and the management grid, markers over buildings in trouble, and the cursor tooltip) plus the centered windows (build catalog, statistics, tech tree, settings) and the game-over panel. It only displays what it's told and reports clicks with signals; main wires it up through the methods below. Escape closes the topmost window (settings, tech tree, statistics, the catalog, then a drawer) before the build tools see it, and with nothing left to cancel it opens the pause menu (Main asks for it); only one drawer is open at a time. Alerts (AlertBoard) come from the buildings' problems, read every alert_refresh real seconds, and from events raised by main (raise_alert) or seen here (the core taking damage).

## Signals

- `tool_selected(tool: int)`: The player picked a tool (a BuildingCatalog kind or BuildController.TOOL_WALL / TOOL_MARK).
- `play_pause_pressed`: The player clicked the play/pause button.
- `speed_step_pressed(direction: int)`: The player clicked slower (-1) or faster (+1).
- `next_wave_pressed`: The player asked to start the next wave now.
- `locate_requested(at: Vector2)`: The player asked to look at *at* (a world position): an alert's Locate or an arrow.
- `quickbar_changed(tools: Array[int])`: The quickbar's active row changed (or its tools): *tools* per slot, for the number keys.
- `enemy_card_closed`: The player closed the enemy card (X or Esc): stop following that enemy.
- `overlay_picked(id: StringName)`: The player picked a map overlay in the drawer ("" for none).
- `overlay_follow_tool_toggled(on: bool)`: The player switched "tools show their overlay" on or off.
- `progress_reset_confirmed`: The player confirmed in the settings that their progress over all runs should start from zero.
- `pause_menu_toggled(open: bool)`: The pause menu opened or closed: the game stands still while it is open.
- `restart_confirmed`: The player confirmed in the pause menu that a new run should start.
- `quit_confirmed`: The player confirmed in the pause menu that the game should quit.

## Properties

- `@export alert_seconds: float = 6.0`: A warning shows in the hint line for this long (show_alert).
- `@export alert_refresh: float = 0.5`: How often (real seconds) building problems are read for the alerts and markers.
- `@export core_alert_seconds: float = 8.0`: How long the "core under attack" alert stays after the last hit (real seconds).
- `@onready floating: FloatingHud = %FloatingHud`
- `@onready game_over_panel: Control = %GameOverPanel`
- `@onready game_over_label: Label = %GameOverLabel`
- `@onready build_catalog: BuildCatalog = %BuildCatalog`
- `@onready settings_window: SettingsWindow = %SettingsWindow`
- `@onready pause_menu: PauseMenu = %PauseMenu`
- `@onready statistics_window: StatisticsWindow = %StatisticsWindow`
- `@onready tech_window: TechWindow = %TechWindow`
- `@onready game_over_tech_button: Button = %GameOverTechButton`
- `@onready minimap: Minimap = floating.minimap`
- `@onready quickbar: Quickbar = floating.quickbar`
- `@onready inspector: Inspector = floating.inspector`
- `@onready enemy_card: EnemyCard = floating.enemy_card`
- `@onready cursor_tooltip: CursorTooltip = floating.cursor_tooltip`
- `@onready upgrade_drawer: UpgradeDrawer = floating.upgrade_drawer`
- `@onready resource_drawer: ResourceDrawer = floating.resource_drawer`
- `@onready overlay_drawer: OverlayDrawer = floating.overlay_drawer`
- `@onready wave_carousel: WaveCarousel = floating.wave_carousel`
- `@onready alert_strip: AlertStrip = floating.alert_strip`
- `@onready exception_overlay: ExceptionOverlay = floating.exception_overlay`

## Constants

- `INSPECT_HINT: String = "Hold right click: details under the cursor"`: The hint line when nothing is selected.

## Methods

- `raise_alert(id: StringName, symbol: StringName, severity: BuildingInfo.Severity, title: String, text: String, at: Variant, seconds: float, arrow: bool = false) -> void`: An event for the alert strip (see AlertBoard.raise): *at* is a world position for Locate (or null); *arrow* points an edge arrow at it while it is off screen.
- `set_core_position(at: Vector2) -> void`: Where the core stands (world position), for its alert.
- `toggle_upgrades() -> void`: Opens or closes the upgrades drawer (U or the grid button); closes the other drawers.
- `toggle_resources() -> void`: Opens or closes the resources drawer (O or the grid button); closes the other drawers.
- `toggle_overlays() -> void`: Opens or closes the overlays drawer (M or the grid button); closes the other drawers.
- `setup_overlays(layers: Array[OverlayLayer], follow_tool: bool) -> void`: The map overlays the drawer offers (MapOverlays.layers) and whether tools bring theirs.
- `show_overlay(id: StringName, chosen: StringName) -> void`: The overlay shown now ("" for none) and the one picked by hand, for the drawer.
- `show_overlay_field(texture: Texture2D, cell: float, tint: Color) -> void`: The active overlay's field for the minimap (see Minimap.show_field).
- `toggle_statistics() -> void`: Opens or closes the statistics window (I or the grid button).
- `toggle_tech() -> void`: Opens or closes the tech tree (T, the tech points in the tracker or the game-over panel).
- `setup_tech(lifetime: LifetimeProgress) -> void`: Hands the tech tree the player's lifetime progress; without it the tree stays shut.
- `quickbar_tools() -> Array[int]`: The quickbar's active row: the tool each number key picks.
- `hide_undiscovered(memory: Texture2D) -> void`: Hides the minimap's overlay field on ground never seen (see Minimap.hide_undiscovered).
- `show_fronts(places: Array[Vector2]) -> void`: The fronts enemies come from, for the minimap (see Minimap.show_fronts).
- `set_world(texture: Texture2D, world_size: int) -> void`: Hands the minimap the world's picture and size (world pixels on a side).
- `show_view(view: Rect2) -> void`: The camera's view in world pixels, for the minimap's frame.
- `toggle_build_catalog() -> void`: Opens or closes the build catalog (C or the grid button).
- `toggle_settings() -> void`
- `open_pause_menu() -> void`: Opens the pause menu (Esc with nothing left to close or cancel).
- `show_time(paused: bool, speed: float) -> void`: Shows whether the game is paused and at what speed it runs.
- `show_resource(resource: int, amount: int, cap: int, sources: Dictionary, net: float, trend: float, limits: PackedStringArray) -> void`: Shows one resource in the HUD (if pinned) and the resources drawer (if open); rubble also prices the quickbar and catalog. See CoreResources.tooltip_for for the arguments.
- `set_core_hp(hp: int, max_hp: int) -> void`
- `show_lifetime(kills: int, worth: float, kill_worth: float, counting: bool) -> void`: The player's totals over all runs (see MilestoneTracker.show_totals).
- `show_tech_points(points: int, affordable: int) -> void`: Tech points to spend and how many tracks they can buy (see MilestoneTracker.show_tech).
- `show_milestone(milestone: MilestoneCatalog.Milestone) -> void`: A lifetime milestone was reached: its pop-up.
- `show_break(seconds: float, next: int) -> void`: A break of *seconds* before wave *next*.
- `show_wave(wave: int) -> void`
- `show_forecast(plan: WavePlan, salvage_share: float = 1.0) -> void`: Shows what the next wave brings (*salvage_share*: the debris efficiency); later waves are planned again.
- `setup_waves(wave_log: WaveLog, plan_source: Callable) -> void`: Hands the wave carousel where waves come from (see WaveCarousel.setup).
- `set_enemies(remaining: int) -> void`
- `set_tool_locked(kind: int, locked: bool) -> void`: Greys out building *kind* in the quickbar and catalog while it is locked (see UpgradeCatalog unlocks).
- `show_tool_cost(kind: int, rubble: int) -> void`: Shows what placing a *kind* costs now in rubble (a generator's price rises).
- `select_tool(tool: int) -> void`: Highlights the slot of the selected tool (also when it was chosen by key).
- `set_buildings(buildings: Buildings) -> void`: Hands down where building state is read from (inspector and tooltips).
- `show_selection(slots: Array[int], refund: int) -> void`: Shows the selection (BuildController.selection_changed) in the inspector, and how to act on it in the hint line.
- `show_hover(slot: int) -> void`: The building under the mouse (BuildController.hover_changed), for the cursor tooltip.
- `show_placement(preview: Dictionary) -> void`: What placing or relocating would do now (BuildController.placement_changed).
- `show_world_hover(text: Dictionary, icon: Texture2D) -> void`: What lies under the cursor besides buildings (a WorldText dictionary; empty = nothing).
- `show_overlay_value(text: String) -> void`: The shown map overlay's line for the spot under the cursor ("" for none), for the tooltip.
- `show_enemy_card(text: Dictionary, icon: Texture2D, hp: float, max_hp: float, description: String) -> void`: Opens or refreshes the enemy card (see EnemyCard.show_enemy).
- `show_alert(text: String) -> void`: A warning in the hint line for alert_seconds, over the selection hint, e.g. a den waking.
- `show_game_over(wave: int) -> void`

## Private methods

`_ready`, `_input`, `_unhandled_input`, `_process`, `_refresh_alerts`, `_show_in_drawer`, `_show_open`, `_refresh_hint`, `_apply_preferences`, `_apply_ui_scale`

## In scenes and resources

- `game/ui/hud.tscn` node `.` (CanvasLayer)

## Uses

[AlertBoard](AlertBoard.md), [AlertStrip](AlertStrip.md), [BuildCatalog](BuildCatalog.md), [BuildController](BuildController.md), [BuildingInfo](BuildingInfo.md), [Buildings](Buildings.md), [CoreResources](CoreResources.md), [CursorTooltip](CursorTooltip.md), [EnemyCard](EnemyCard.md), [ExceptionOverlay](ExceptionOverlay.md), [FloatingHud](FloatingHud.md), [FrameCosts](FrameCosts.md), [Inspector](Inspector.md), [LifetimeProgress](LifetimeProgress.md), [ManagementGrid](ManagementGrid.md), [MilestoneCatalog](MilestoneCatalog.md), [Minimap](Minimap.md), [Network](Network.md), [OverlayDrawer](OverlayDrawer.md), [OverlayLayer](OverlayLayer.md), [PauseMenu](PauseMenu.md), [Quickbar](Quickbar.md), [ResourceCatalog](ResourceCatalog.md), [ResourceDrawer](ResourceDrawer.md), [SettingsWindow](SettingsWindow.md), [StatisticsWindow](StatisticsWindow.md), [TechWindow](TechWindow.md), [UiContent](UiContent.md), [UiPreferences](UiPreferences.md), [UpgradeDrawer](UpgradeDrawer.md), [WaveCarousel](WaveCarousel.md), [WaveLog](WaveLog.md), [WavePlan](WavePlan.md)

## Used by

[Main](Main.md)
