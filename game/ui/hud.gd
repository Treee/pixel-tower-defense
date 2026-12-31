class_name Hud
extends CanvasLayer
## The run's HUD. The floating modules (FloatingHud: core and resources with the alert strip,
## the wave carousel, time, hint line, quickbar, bottom right the selection inspector, the
## drawers and the management grid, markers over buildings in trouble, and the cursor tooltip)
## plus the centered windows (build catalog, statistics, tech tree, settings) and the game-over panel. It only displays
## what it's told and reports clicks with signals; main wires it up through the methods below.
## Escape closes the topmost window (settings, tech tree, statistics, the catalog, then a drawer) before the build
## tools see it, and with nothing left to cancel it opens the pause menu (Main asks for it); only one drawer is open at a time. Alerts (AlertBoard) come from the buildings'
## problems, read every alert_refresh real seconds, and from events raised by main (raise_alert)
## or seen here (the core taking damage).

## The player picked a tool (a BuildingCatalog kind or BuildController.TOOL_WALL / TOOL_MARK).
signal tool_selected(tool: int)
## The player clicked the play/pause button.
signal play_pause_pressed
## The player clicked slower (-1) or faster (+1).
signal speed_step_pressed(direction: int)
## The player asked to start the next wave now.
signal next_wave_pressed
## The player asked to look at [param at] (a world position): an alert's Locate or an arrow.
signal locate_requested(at: Vector2)
## The quickbar's active row changed (or its tools): [param tools] per slot, for the number keys.
signal quickbar_changed(tools: Array[int])
## The player closed the enemy card (X or Esc): stop following that enemy.
signal enemy_card_closed
## The player picked a map overlay in the drawer ("" for none).
signal overlay_picked(id: StringName)
## The player switched "tools show their overlay" on or off.
signal overlay_follow_tool_toggled(on: bool)
## The player confirmed in the settings that their progress over all runs should start from zero.
signal progress_reset_confirmed
## The pause menu opened or closed: the game stands still while it is open.
signal pause_menu_toggled(open: bool)
## The player confirmed in the pause menu that a new run should start.
signal restart_confirmed
## The player confirmed in the pause menu that the game should quit.
signal quit_confirmed

## The hint line when nothing is selected.
const INSPECT_HINT: String = "Hold right click: details under the cursor"

## A warning shows in the hint line for this long (show_alert).
@export var alert_seconds: float = 6.0
var _alert: String = ""
var _alert_left: float = 0.0
var _selection_hint: String = INSPECT_HINT
# Per resource: [nearly full, losing income], for the grid's storage dot.
var _pressure: Dictionary[int, Array] = {}
# Per resource: the latest show_resource arguments after the id, replayed when the drawer opens.
var _last_resources: Dictionary[int, Array] = {}

## How often (real seconds) building problems are read for the alerts and markers.
@export var alert_refresh: float = 0.5
## How long the "core under attack" alert stays after the last hit (real seconds).
@export var core_alert_seconds: float = 8.0
var _board: AlertBoard = AlertBoard.new()
var _buildings: Buildings
var _next_alerts_msec: int = 0
var _core_hp: int = -1
var _core_at: Vector2 = Vector2.ZERO

@onready var floating: FloatingHud = %FloatingHud
@onready var game_over_panel: Control = %GameOverPanel
@onready var game_over_label: Label = %GameOverLabel
@onready var build_catalog: BuildCatalog = %BuildCatalog
@onready var settings_window: SettingsWindow = %SettingsWindow
@onready var pause_menu: PauseMenu = %PauseMenu
@onready var statistics_window: StatisticsWindow = %StatisticsWindow
@onready var tech_window: TechWindow = %TechWindow
@onready var game_over_tech_button: Button = %GameOverTechButton
@onready var minimap: Minimap = floating.minimap
@onready var quickbar: Quickbar = floating.quickbar
@onready var inspector: Inspector = floating.inspector
@onready var enemy_card: EnemyCard = floating.enemy_card
@onready var cursor_tooltip: CursorTooltip = floating.cursor_tooltip
@onready var upgrade_drawer: UpgradeDrawer = floating.upgrade_drawer
@onready var resource_drawer: ResourceDrawer = floating.resource_drawer
@onready var overlay_drawer: OverlayDrawer = floating.overlay_drawer
@onready var wave_carousel: WaveCarousel = floating.wave_carousel
@onready var alert_strip: AlertStrip = floating.alert_strip
@onready var exception_overlay: ExceptionOverlay = floating.exception_overlay


func _ready() -> void:
	game_over_panel.hide()
	floating.quickbar.tool_selected.connect(tool_selected.emit)
	build_catalog.tool_selected.connect(tool_selected.emit)
	build_catalog.visibility_changed.connect(_show_open)
	floating.time_module.play_pause_pressed.connect(play_pause_pressed.emit)
	floating.time_module.speed_step_pressed.connect(speed_step_pressed.emit)
	floating.time_module.next_wave_pressed.connect(next_wave_pressed.emit)
	floating.time_module.settings_pressed.connect(settings_window.toggle)
	settings_window.progress_reset_confirmed.connect(progress_reset_confirmed.emit)
	settings_window.visibility_changed.connect(func() -> void: pause_menu.show_buttons(not settings_window.visible))
	pause_menu.settings_pressed.connect(settings_window.toggle)
	pause_menu.toggled.connect(pause_menu_toggled.emit)
	pause_menu.restart_confirmed.connect(restart_confirmed.emit)
	pause_menu.quit_confirmed.connect(quit_confirmed.emit)
	var grid: ManagementGrid = floating.management_grid
	grid.build_pressed.connect(toggle_build_catalog)
	grid.upgrades_pressed.connect(toggle_upgrades)
	grid.resources_pressed.connect(toggle_resources)
	grid.statistics_pressed.connect(toggle_statistics)
	grid.overlays_pressed.connect(toggle_overlays)
	overlay_drawer.visibility_changed.connect(_show_open)
	overlay_drawer.layer_picked.connect(overlay_picked.emit)
	overlay_drawer.follow_tool_toggled.connect(overlay_follow_tool_toggled.emit)
	statistics_window.visibility_changed.connect(_show_open)
	floating.milestone_tracker.tech_pressed.connect(toggle_tech)
	game_over_tech_button.pressed.connect(toggle_tech)
	minimap.navigate_requested.connect(locate_requested.emit)
	quickbar.layout_changed.connect(quickbar_changed.emit)
	quickbar.edited.connect(func() -> void: Preferences.set_quickbar(quickbar.names()))
	quickbar.load_names(Preferences.quickbar)
	upgrade_drawer.affordable_changed.connect(grid.show_affordable_upgrades)
	upgrade_drawer.visibility_changed.connect(_show_open)
	resource_drawer.visibility_changed.connect(_show_open)
	resource_drawer.setup(Preferences.pinned_ids())
	resource_drawer.pin_toggled.connect(Preferences.set_pinned)
	alert_strip.locate_requested.connect(locate_requested.emit)
	enemy_card.closed.connect(enemy_card_closed.emit)
	exception_overlay.locate_requested.connect(locate_requested.emit)
	Preferences.hud_changed.connect(_apply_preferences)
	get_viewport().size_changed.connect(_apply_ui_scale)
	_apply_preferences()
	_refresh_hint()
	select_tool(BuildController.TOOL_NONE) # Nothing on the cursor at the start.


func _input(event: InputEvent) -> void:
	# A right click is also "cancel"; it stays a world command.
	if not event.is_action_pressed(&"cancel") or event is InputEventMouseButton:
		return
	if settings_window.visible:
		settings_window.close()
	elif pause_menu.visible:
		pause_menu.close()
	elif tech_window.visible:
		tech_window.close()
	elif statistics_window.visible:
		statistics_window.close()
	elif build_catalog.visible:
		build_catalog.close()
	elif upgrade_drawer.visible:
		upgrade_drawer.close()
	elif resource_drawer.visible:
		resource_drawer.close()
	elif overlay_drawer.visible:
		overlay_drawer.close()
	elif enemy_card.visible:
		enemy_card.close()
	elif alert_strip.close_list():
		pass
	else:
		return
	get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"quickbar_next_row"):
		quickbar.next_row()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	var cost_start: int = Time.get_ticks_usec()
	if _alert_left > 0.0:
		_alert_left -= delta
		if _alert_left <= 0.0:
			_refresh_hint()
	var now: int = Time.get_ticks_msec() # Real time, so alerts update while paused too.
	if now >= _next_alerts_msec:
		_next_alerts_msec = now + roundi(alert_refresh * 1000.0)
		_refresh_alerts(now)
	FrameCosts.add(&"hud", cost_start)


func _refresh_alerts(now: int) -> void:
	if _buildings != null:
		var problems: Array[Dictionary] = _buildings.problems()
		_board.set_problems(problems)
		exception_overlay.show_problems(problems)
	var alerts: Array[AlertBoard.Alert] = _board.alerts(now)
	alert_strip.show_alerts(alerts)
	exception_overlay.show_threats(alerts)
	minimap.show_threats(alerts)


## An event for the alert strip (see AlertBoard.raise): [param at] is a world position for
## Locate (or null); [param arrow] points an edge arrow at it while it is off screen.
func raise_alert(id: StringName, symbol: StringName, severity: BuildingInfo.Severity, title: String, text: String,
		at: Variant, seconds: float, arrow: bool = false) -> void:
	var now: int = Time.get_ticks_msec()
	_board.raise(id, symbol, severity, title, text, at, now, seconds, arrow)
	_refresh_alerts(now)


## Where the core stands (world position), for its alert.
func set_core_position(at: Vector2) -> void:
	_core_at = at


## Opens or closes the upgrades drawer (U or the grid button); closes the other drawers.
func toggle_upgrades() -> void:
	if upgrade_drawer.visible:
		upgrade_drawer.close()
	else:
		resource_drawer.close()
		overlay_drawer.close()
		upgrade_drawer.open()


## Opens or closes the resources drawer (O or the grid button); closes the other drawers.
func toggle_resources() -> void:
	if resource_drawer.visible:
		resource_drawer.close()
	else:
		upgrade_drawer.close()
		overlay_drawer.close()
		resource_drawer.open()
		# The drawer is fed only while open, so it starts from the latest values.
		for resource: int in _last_resources:
			_show_in_drawer(resource)


func _show_in_drawer(resource: int) -> void:
	var last: Array = _last_resources[resource]
	var sources: Dictionary = last[2]
	resource_drawer.show_resource(resource, last[0], last[1], CoreResources.is_losing(sources), last[3],
		CoreResources.tooltip_for(resource, last[0], last[1], sources, last[3], last[4], last[5]))


## Opens or closes the overlays drawer (M or the grid button); closes the other drawers.
func toggle_overlays() -> void:
	if overlay_drawer.visible:
		overlay_drawer.close()
	else:
		upgrade_drawer.close()
		resource_drawer.close()
		overlay_drawer.open()


## The map overlays the drawer offers (MapOverlays.layers) and whether tools bring theirs.
func setup_overlays(layers: Array[OverlayLayer], follow_tool: bool) -> void:
	overlay_drawer.setup(layers, follow_tool)


## The overlay shown now ("" for none) and the one picked by hand, for the drawer.
func show_overlay(id: StringName, chosen: StringName) -> void:
	overlay_drawer.show_active(id, chosen)


## The active overlay's field for the minimap (see Minimap.show_field).
func show_overlay_field(texture: Texture2D, cell: float, tint: Color) -> void:
	minimap.show_field(texture, cell, tint)


## Opens or closes the statistics window (I or the grid button).
func toggle_statistics() -> void:
	statistics_window.toggle()


## Opens or closes the tech tree (T, the tech points in the tracker or the game-over panel).
func toggle_tech() -> void:
	tech_window.toggle()


## Hands the tech tree the player's lifetime progress; without it the tree stays shut.
func setup_tech(lifetime: LifetimeProgress) -> void:
	tech_window.setup(lifetime)
	game_over_tech_button.show()


## The quickbar's active row: the tool each number key picks.
func quickbar_tools() -> Array[int]:
	return quickbar.active_tools()


## Hides the minimap's overlay field on ground never seen (see Minimap.hide_undiscovered).
func hide_undiscovered(memory: Texture2D) -> void:
	minimap.hide_undiscovered(memory)


## The fronts enemies come from, for the minimap (see Minimap.show_fronts).
func show_fronts(places: Array[Vector2]) -> void:
	minimap.show_fronts(places)


## Hands the minimap the world's picture and size (world pixels on a side).
func set_world(texture: Texture2D, world_size: int) -> void:
	minimap.setup(texture, world_size)


## The camera's view in world pixels, for the minimap's frame.
func show_view(view: Rect2) -> void:
	minimap.show_view(view)


## Opens or closes the build catalog (C or the grid button).
func toggle_build_catalog() -> void:
	build_catalog.toggle()


func toggle_settings() -> void:
	settings_window.toggle()


## Opens the pause menu (Esc with nothing left to close or cancel).
func open_pause_menu() -> void:
	pause_menu.open()


func _show_open() -> void:
	floating.management_grid.show_open(build_catalog.visible, upgrade_drawer.visible, resource_drawer.visible,
		statistics_window.visible, overlay_drawer.visible)


## Shows whether the game is paused and at what speed it runs.
func show_time(paused: bool, speed: float) -> void:
	floating.time_module.show_time(paused, speed)


## Shows one resource in the HUD (if pinned) and the resources drawer (if open); rubble also
## prices the quickbar and catalog. See CoreResources.tooltip_for for the arguments.
func show_resource(resource: int, amount: int, cap: int, sources: Dictionary, net: float, trend: float,
		limits: PackedStringArray) -> void:
	floating.core_resources.show_resource(resource, amount, cap, sources, net, trend, limits)
	var losing: bool = CoreResources.is_losing(sources)
	_last_resources[resource] = [amount, cap, sources, net, trend, limits]
	if resource_drawer.visible:
		_show_in_drawer(resource)
	if resource == ResourceCatalog.RUBBLE:
		floating.quickbar.set_budget(amount)
		build_catalog.set_budget(amount)
	var nearly_full: bool = UiContent.warns_when_full(resource) and cap > 0 and amount >= cap * UiContent.NEAR_FULL
	var pressure: Array = [nearly_full, losing and UiContent.warns_when_full(resource)]
	if _pressure.get(resource, []) != pressure:
		_pressure[resource] = pressure
		var any_full: bool = false
		var any_losing: bool = false
		for state: Array in _pressure.values():
			any_full = any_full or state[0]
			any_losing = any_losing or state[1]
		floating.management_grid.show_storage_pressure(any_full, any_losing)


func set_core_hp(hp: int, max_hp: int) -> void:
	floating.core_resources.set_core_hp(hp, max_hp)
	if _core_hp >= 0 and hp < _core_hp:
		raise_alert(&"core", &"alert", BuildingInfo.Severity.DANGER, "Core under attack",
			"Core %d / %d" % [hp, max_hp], _core_at, core_alert_seconds, true)
	_core_hp = hp


## The player's totals over all runs (see MilestoneTracker.show_totals).
func show_lifetime(kills: int, worth: float, kill_worth: float, counting: bool) -> void:
	floating.milestone_tracker.show_totals(kills, worth, kill_worth, counting)


## Tech points to spend and how many tracks they can buy (see MilestoneTracker.show_tech).
func show_tech_points(points: int, affordable: int) -> void:
	floating.milestone_tracker.show_tech(points, affordable)


## A lifetime milestone was reached: its pop-up.
func show_milestone(milestone: MilestoneCatalog.Milestone) -> void:
	floating.milestone_popup.show_milestone(milestone)


## A break of [param seconds] before wave [param next].
func show_break(seconds: float, next: int) -> void:
	floating.time_module.show_break(next, seconds)
	wave_carousel.show_state(next, false)


func show_wave(wave: int) -> void:
	floating.time_module.show_wave(wave)
	wave_carousel.show_state(wave, true)


## Shows what the next wave brings ([param salvage_share]: the debris efficiency); later waves
## are planned again.
func show_forecast(plan: WavePlan, salvage_share: float = 1.0) -> void:
	wave_carousel.forecast_changed(plan, salvage_share)


## Hands the wave carousel where waves come from (see WaveCarousel.setup).
func setup_waves(wave_log: WaveLog, plan_source: Callable) -> void:
	wave_carousel.setup(wave_log, plan_source)
	statistics_window.setup(wave_log, _buildings, _last_resources)


func set_enemies(remaining: int) -> void:
	floating.time_module.set_enemies(remaining)


## Greys out building [param kind] in the quickbar and catalog while it is locked (see
## UpgradeCatalog unlocks).
func set_tool_locked(kind: int, locked: bool) -> void:
	floating.quickbar.set_tool_locked(kind, locked)
	build_catalog.set_tool_locked(kind, locked)


## Shows what placing a [param kind] costs now in rubble (a generator's price rises).
func show_tool_cost(kind: int, rubble: int) -> void:
	floating.quickbar.show_tool_cost(kind, rubble)
	build_catalog.show_tool_cost(kind, rubble)


## Highlights the slot of the selected tool (also when it was chosen by key).
func select_tool(tool: int) -> void:
	floating.quickbar.select_tool(tool)


## Hands down where building state is read from (inspector and tooltips).
func set_buildings(buildings: Buildings) -> void:
	_buildings = buildings
	inspector.setup(buildings)
	cursor_tooltip.setup(buildings)


## Shows the selection (BuildController.selection_changed) in the inspector, and how to act on
## it in the hint line.
func show_selection(slots: Array[int], refund: int) -> void:
	inspector.show_selection(slots, refund)
	var count: int = slots.size()
	if count == 0 or slots[0] == Network.CORE:
		_selection_hint = INSPECT_HINT
	elif count == 1:
		_selection_hint = "Drag it to move  ·  drag on ground to copy  ·  Del: sell (+%d)  ·  Right click: deselect, hold: details" % refund
	else:
		_selection_hint = "Drag to move  ·  Del: sell %d (+%d)  ·  Right click: deselect, hold: details" % [count, refund]
	_refresh_hint()


## The building under the mouse (BuildController.hover_changed), for the cursor tooltip.
func show_hover(slot: int) -> void:
	cursor_tooltip.show_hover(slot)


## What placing or relocating would do now (BuildController.placement_changed).
func show_placement(preview: Dictionary) -> void:
	cursor_tooltip.show_placement(preview)


## What lies under the cursor besides buildings (a WorldText dictionary; empty = nothing).
func show_world_hover(text: Dictionary, icon: Texture2D) -> void:
	cursor_tooltip.show_world(text, icon)


## The shown map overlay's line for the spot under the cursor ("" for none), for the tooltip.
func show_overlay_value(text: String) -> void:
	cursor_tooltip.show_overlay_value(text)


## Opens or refreshes the enemy card (see EnemyCard.show_enemy).
func show_enemy_card(text: Dictionary, icon: Texture2D, hp: float, max_hp: float, description: String) -> void:
	enemy_card.show_enemy(text, icon, hp, max_hp, description)


## A warning in the hint line for alert_seconds, over the selection hint, e.g. a den waking.
func show_alert(text: String) -> void:
	_alert = text
	_alert_left = alert_seconds
	_refresh_hint()


func _refresh_hint() -> void:
	floating.hint_label.text = _alert if _alert_left > 0.0 else _selection_hint


func show_game_over(wave: int) -> void:
	floating.time_module.stop()
	game_over_label.text = "The core was destroyed in wave %d." % wave
	game_over_panel.show()


func _apply_preferences() -> void:
	var pinned: Array[int] = Preferences.pinned_ids()
	floating.core_resources.set_pinned(pinned)
	resource_drawer.show_pinned(pinned)
	_apply_ui_scale()


## Scales the HUD and its windows by the interface size, leaving the map's zoom alone: each
## full-screen root is made smaller by the scale and then scaled up to fill the screen again,
## so anchors keep working.
func _apply_ui_scale() -> void:
	var ui_scale: float = Preferences.ui_scale
	var screen: Vector2 = get_viewport().get_visible_rect().size
	for root: Control in [floating, build_catalog, tech_window, pause_menu, settings_window, game_over_panel] as Array[Control]:
		root.set_anchors_preset(Control.PRESET_TOP_LEFT)
		# Grow toward the bottom right, or a new size is applied around the old center.
		root.grow_horizontal = Control.GROW_DIRECTION_END
		root.grow_vertical = Control.GROW_DIRECTION_END
		root.scale = Vector2.ONE * ui_scale
		root.size = screen / ui_scale
		root.position = Vector2.ZERO
