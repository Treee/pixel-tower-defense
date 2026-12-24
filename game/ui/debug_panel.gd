class_name DebugPanel
extends CanvasLayer
## Lists the debug tools: debug keys (read live from the Input Map), switches for the world's
## debug settings, the time of day and a few cheats (Debug tab), the map builder (Map tab:
## MapTools) and the spawn controller (Spawns tab: SpawnTools). Opens with ~ (toggle_debug_panel). Only
## signals what the player picks; main applies it and hands the current values back through
## [method show_settings].

## A switch or the time slider changed: [param setting] is one of the TOGGLES ids,
## &"time_of_day" ([param value] a float, 0-1), &"bot_profile" (an index) or
## &"turret_element" (an ElementCatalog id); switches send a bool.
signal setting_changed(setting: StringName, value: Variant)
## A cheat button was pressed: one of the CHEATS ids.
signal cheat_pressed(cheat: StringName)

## Keys listed: [action, what it does].
const KEYS: Array[Array] = [
	[&"toggle_debug_panel", "This panel"],
	[&"toggle_debug", "Stats overlay (FPS, GPU time, wave readout)"],
	[&"toggle_lighting", "Lighting on / off"],
	[&"toggle_post_fx", "Screen glow and grading on / off"],
	[&"toggle_overlays", "Map overlays (firepower; noise and bot fronts under Developer)"],
	[&"next_wave", "Start the next wave now"],
	[&"restart", "Restart the run"],
	[&"time_play_pause", "Pause / play"],
	[&"time_slower", "Slower"],
	[&"time_faster", "Faster"],
	[&"toggle_upgrades", "Upgrades panel"],
	[&"toggle_bot", "Bot plays on / off"],
]
## Switches: [id, label]. Main maps each id to the setting it controls.
const TOGGLES: Array[Array] = [
	[&"lighting", "Lighting (sun, shadows, glow)"],
	[&"post_fx", "Screen glow and grading"],
	[&"canopies", "Tree crowns (canopies)"],
	[&"cloud_shadows", "Cloud shadows"],
	[&"day_cycle", "Day cycle runs"],
	[&"fog_of_war", "Fog of war"],
	[&"hide_unexplored", "Unexplored ground is black"],
	[&"contours", "Contour lines"],
	[&"flow_view", "Enemy path field (flow view)"],
	[&"line_of_sight", "Line of sight for turrets"],
	[&"horde_textured", "Pixel horde: textured look"],
	[&"stats_overlay", "Stats overlay"],
	[&"bot", "Bot plays the run"],
]
## Key names shown as the symbol on the key.
const KEY_SYMBOLS: Dictionary[String, String] = {
	"QuoteLeft": "~", "Minus": "-", "Equal": "=", "Kp Add": "Num +", "Kp Subtract": "Num -",
}
## Elements the turret element picker offers: [ElementCatalog id, label], with charges that
## never run out; in play only a refinery's aura gives an element (roster step 3).
const TURRET_ELEMENTS: Array[Array] = [
	[ElementCatalog.NONE, "Plain"],
	[ElementCatalog.FIRE, "Fire (burns; not wet enemies)"],
	[ElementCatalog.FROST, "Frost (chills; freezes wet)"],
	[ElementCatalog.ELECTRIC, "Lightning (more damage to wet)"],
	[ElementCatalog.ACID, "Acid (corrodes)"],
	[ElementCatalog.POISON, "Poison (damage over time)"],
]
## Cheat buttons: [id, label].
const CHEATS: Array[Array] = [
	[&"add_rubble", "+1,000 rubble"],
	[&"add_ore", "+200 ore"],
	[&"heal_core", "Heal core"],
	[&"next_wave", "Next wave"],
	[&"unlock_all", "Unlock all turrets"],
]

## The Map and Spawns tabs (main connects to their signals).
@onready var map_tools: MapTools = %Map
@onready var spawn_tools: SpawnTools = %Spawns
@onready var _keys: GridContainer = %Keys
@onready var _toggles: VBoxContainer = %Toggles
@onready var _time_slider: HSlider = %TimeSlider
@onready var _time_label: Label = %TimeLabel
@onready var _cheats: HFlowContainer = %Cheats

var _switches: Dictionary[StringName, CheckButton] = {}
var _bot_profile: OptionButton
var _turret_element: OptionButton


func _ready() -> void:
	visible = false
	for row: Array in KEYS:
		_add_label(_keys, key_text(row[0]))
		_add_label(_keys, row[1])
	for row: Array in TOGGLES:
		var id: StringName = row[0]
		var switch: CheckButton = CheckButton.new()
		switch.text = row[1]
		switch.focus_mode = Control.FOCUS_NONE
		switch.toggled.connect(func(on: bool) -> void: setting_changed.emit(id, on))
		_toggles.add_child(switch)
		_switches[id] = switch
	_add_bot_profiles()
	_add_turret_elements()
	_time_slider.value_changed.connect(_on_time_changed)
	for row: Array in CHEATS:
		var id: StringName = row[0]
		var button: Button = Button.new()
		button.text = row[1]
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(func() -> void: cheat_pressed.emit(id))
		_cheats.add_child(button)


# A dropdown of the bot's play styles under its switch (setting &"bot_profile" = the index).
func _add_bot_profiles() -> void:
	var row: HBoxContainer = HBoxContainer.new()
	_add_label(row, "Bot profile")
	_bot_profile = OptionButton.new()
	_bot_profile.focus_mode = Control.FOCUS_NONE
	for index: int in BotPlayer.PROFILES.size():
		_bot_profile.add_item(BotPlayer.PROFILES[index].display_name, index)
		_bot_profile.set_item_tooltip(index, BotPlayer.PROFILES[index].description)
	_bot_profile.item_selected.connect(func(index: int) -> void: setting_changed.emit(&"bot_profile", index))
	row.add_child(_bot_profile)
	_toggles.add_child(row)


# A dropdown setting the element every turret fires, new ones too (setting &"turret_element").
func _add_turret_elements() -> void:
	var row: HBoxContainer = HBoxContainer.new()
	_add_label(row, "Turret element")
	_turret_element = OptionButton.new()
	_turret_element.focus_mode = Control.FOCUS_NONE
	_turret_element.tooltip_text = "Every turret's shots carry this element, turrets built later too"
	for row_data: Array in TURRET_ELEMENTS:
		_turret_element.add_item(row_data[1], row_data[0])
	_turret_element.item_selected.connect(func(index: int) -> void:
		setting_changed.emit(&"turret_element", _turret_element.get_item_id(index)))
	row.add_child(_turret_element)
	_toggles.add_child(row)


func toggle() -> void:
	visible = not visible
	if not visible:
		# Closing the panel puts the mouse back to building.
		map_tools.stop_tools()
		spawn_tools.stop_tools()


## Shows the current values (setting id → bool, plus &"time_of_day" → float,
## &"bot_profile" → index and &"turret_element" → ElementCatalog id) without emitting
## [signal setting_changed].
func show_settings(values: Dictionary[StringName, Variant]) -> void:
	for id: StringName in values:
		if _switches.has(id):
			_switches[id].set_pressed_no_signal(values[id])
	if values.has(&"bot_profile"):
		_bot_profile.select(values[&"bot_profile"])
	if values.has(&"turret_element"):
		_turret_element.select(_turret_element.get_item_index(values[&"turret_element"]))
	if values.has(&"time_of_day"):
		_time_slider.set_value_no_signal(values[&"time_of_day"])
		_time_label.text = time_text(values[&"time_of_day"])


## The key bound to [param action], as the player's keyboard labels it.
static func key_text(action: StringName) -> String:
	if not InputMap.has_action(action):
		return "?"
	var names: PackedStringArray = []
	for event: InputEvent in InputMap.action_get_events(action):
		var key: InputEventKey = event as InputEventKey
		var text: String = event.as_text()
		if key != null and key.physical_keycode != KEY_NONE:
			text = OS.get_keycode_string(DisplayServer.keyboard_get_keycode_from_physical(key.physical_keycode))
		text = KEY_SYMBOLS.get(text, text)
		if not names.has(text):
			names.append(text)
	return " / ".join(names)


## A time of day (0-1, 0 = midnight) as a clock, e.g. "06:00".
static func time_text(t: float) -> String:
	var minutes: int = roundi(t * 24.0 * 60.0) % (24 * 60)
	return "%02d:%02d" % [floori(minutes / 60.0), minutes % 60]


func _on_time_changed(value: float) -> void:
	_time_label.text = time_text(value)
	setting_changed.emit(&"time_of_day", value)


func _add_label(parent: Control, text: String) -> void:
	var label: Label = Label.new()
	label.text = text
	parent.add_child(label)
