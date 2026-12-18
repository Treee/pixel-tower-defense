class_name UpgradeDrawer
extends PanelContainer
## The upgrades drawer, opening upward above the management grid: every global upgrade track
## of this run, grouped by its catalog group (Logistics, Storage, ... then one group per turret
## with its unlock first), built from UpgradeCatalog so new tracks show up without scene edits.
## Search and a "can buy" filter narrow the list. Buying sends buy_pressed; the levels and
## prices come from RunState.

signal buy_pressed(track: int)
## How many tracks can be bought right now changed (for the grid's badge).
signal affordable_changed(count: int)

## Why a track can or can't be bought, in the order they are checked.
enum State { AVAILABLE, MAXED, LOCKED, NEEDS_STORAGE, SHORT }

const ROW_SCENE: PackedScene = preload("res://game/ui/hud/upgrade_row.tscn")

## Height of the scrolling list, in pixels.
@export var list_height: float = 300.0

var _run_state: RunState
var _rows: Dictionary[int, UpgradeRow] = {}
# Group heading -> the rows under it, to hide a heading whose rows are all filtered out.
var _headings: Dictionary[Control, Array] = {}
var _states: Dictionary[int, State] = {}
var _dirty: bool = true
var _affordable: int = -1

@onready var tabs: TabBar = %Tabs
@onready var search: LineEdit = %Search
@onready var affordable_check: CheckBox = %AffordableCheck
@onready var close_button: Button = %CloseButton
@onready var scroll: ScrollContainer = %Scroll
@onready var list: VBoxContainer = %List


## The state of [param track] for [param run_state]: what the buy button shows.
static func state_of(run_state: RunState, track: int) -> State:
	var level: int = run_state.upgrade_level(track)
	if UpgradeCatalog.is_maxed(track, level):
		return State.MAXED
	var needs: int = UpgradeCatalog.required_unlock(track)
	if needs >= 0 and run_state.upgrade_level(needs) == 0:
		return State.LOCKED
	if run_state.needs_storage(track):
		return State.NEEDS_STORAGE
	if not run_state.can_afford(run_state.upgrade_cost(track), UpgradeCatalog.currency(track)):
		return State.SHORT
	return State.AVAILABLE


## The tracks in list order, by group: economy groups as the catalog orders them, then a
## group per turret with its unlock first.
static func grouped_tracks() -> Dictionary[String, Array]:
	var groups: Dictionary[String, Array] = {}
	for track: int in UpgradeCatalog.count():
		var group: String = UpgradeCatalog.GROUPS[track]
		if not groups.has(group):
			groups[group] = []
		if UpgradeCatalog.is_unlock(track):
			groups[group].push_front(track)
		else:
			groups[group].append(track)
	return groups


func _ready() -> void:
	hide()
	close_button.icon = UiIcons.symbol(&"close")
	scroll.custom_minimum_size.y = list_height
	for tab: int in UpgradeCatalog.TAB_NAMES.size():
		tabs.add_tab(UpgradeCatalog.TAB_NAMES[tab])
	tabs.tab_changed.connect(func(_tab: int) -> void:
		scroll.scroll_vertical = 0
		_apply_filter())
	var groups: Dictionary[String, Array] = grouped_tracks()
	for group: String in groups:
		var heading: Control = _heading(group, UpgradeCatalog.kind_of(groups[group][0]))
		list.add_child(heading)
		_headings[heading] = []
		for track: int in groups[group]:
			var row: UpgradeRow = ROW_SCENE.instantiate()
			list.add_child(row)
			row.setup(track)
			row.buy_pressed.connect(buy_pressed.emit)
			_rows[track] = row
			_headings[heading].append(row)
	search.text_changed.connect(func(_text: String) -> void: _apply_filter())
	affordable_check.toggled.connect(func(_on: bool) -> void: _apply_filter())
	close_button.pressed.connect(close)


## Hands down where levels and amounts are read from.
func setup(run_state: RunState) -> void:
	_run_state = run_state
	_run_state.upgrade_changed.connect(func(_track: int, _level: int) -> void: _dirty = true)
	_run_state.resource_changed.connect(func(_resource: int, _amount: int) -> void: _dirty = true)
	_dirty = true


func open() -> void:
	show()
	_dirty = true


func close() -> void:
	hide()
	search.release_focus()


func _process(_delta: float) -> void:
	# Many resource changes can land in one frame: recount once per frame at most.
	if not _dirty or _run_state == null:
		return
	_dirty = false
	var affordable: int = 0
	var per_tab: Array[int] = []
	per_tab.resize(UpgradeCatalog.TAB_NAMES.size())
	for track: int in _rows:
		_states[track] = state_of(_run_state, track)
		if _states[track] == State.AVAILABLE:
			affordable += 1
			per_tab[UpgradeCatalog.tab_of(track)] += 1
	for tab: int in per_tab.size():
		var title: String = UpgradeCatalog.TAB_NAMES[tab]
		tabs.set_tab_title(tab, "%s (%d)" % [title, per_tab[tab]] if per_tab[tab] > 0 else title)
	if affordable != _affordable:
		_affordable = affordable
		affordable_changed.emit(affordable)
	if visible:
		for track: int in _rows:
			_rows[track].show_state(_run_state.upgrade_level(track), _run_state.upgrade_cost(track), _states[track])
		_apply_filter()


func _apply_filter() -> void:
	var needle: String = search.text.strip_edges().to_lower()
	for heading: Control in _headings:
		var any: bool = false
		for row: UpgradeRow in _headings[heading]:
			var text: String = "%s %s %s" % [UpgradeCatalog.NAMES[row.track], UpgradeCatalog.GROUPS[row.track],
				UpgradeCatalog.DESCRIPTIONS[row.track]]
			# A search looks through every tab; without one, only the chosen tab shows.
			var shown: bool = text.to_lower().contains(needle) if not needle.is_empty() \
				else UpgradeCatalog.tab_of(row.track) == tabs.current_tab
			row.visible = shown \
				and (not affordable_check.button_pressed or _states.get(row.track, State.SHORT) == State.AVAILABLE)
			any = any or row.visible
		heading.visible = any


func _heading(group: String, kind: int) -> Control:
	var row: HBoxContainer = HBoxContainer.new()
	row.name = group + "Heading"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if kind >= 0:
		var icon: TextureRect = TextureRect.new()
		icon.texture = UiIcons.building(kind, 2)
		icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(icon)
	var label: Label = Label.new()
	label.text = group
	label.add_theme_color_override(&"font_color", get_theme_color(&"selection", &"UiTokens"))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(label)
	return row
