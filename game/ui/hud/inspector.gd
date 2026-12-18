class_name Inspector
extends PanelContainer
## The selection inspector above the management grid. One building (or the core): icon, name,
## status, meters (health when damaged, ammo, build progress, stores, XP), stats, and the
## controls the building has (extractor mode, a relay's supply order, the core's overdrive),
## then Relocate and Sell. Several buildings: a button per kind with its count (click to keep
## only that kind), the trouble among them, the extractor mode for all selected extractors
## (none lit when mixed), Relocate, and Sell with a second click to confirm. Everything is
## composed from BuildingInfo's capability flags; nothing here knows building kinds.

## The player picked [param mode] for the extractors in [param slots].
signal mode_set(slots: Array[int], mode: int)
signal supply_mode_toggled(relay: int)
## Connection [param id] of [param relay] moved [param step] places in the serving order.
signal connection_moved(relay: int, id: int, step: int)
signal overdrive_toggled
signal relocate_pressed
signal sell_pressed
## Keep only the selected buildings of [param kind].
signal narrow_pressed(kind: int)
signal close_pressed

const METER_SCENE: PackedScene = preload("res://game/ui/hud/meter_row.tscn")
## A group is summed at most this often (milliseconds of real time).
const GROUP_REFRESH_MSEC: int = 250
## How long a group's Sell waits for the confirming click.
const SELL_CONFIRM_MSEC: int = 3000
const MAX_CONNECTIONS_HEIGHT: float = 150.0
const CONNECTION_ROW_HEIGHT: float = 22.0

var _buildings: Buildings
var _slots: Array[int] = []
var _refund: int = 0
var _meters: Array[MeterRow] = []
var _mode_targets: Array[int] = []
var _mode_buttons: Array[Button] = []
# What the connection rows and group buttons show now: they are rebuilt only when it changes
# (rebuilding every frame would swallow clicks).
var _connections_shown: String = ""
var _load_bars: Array[ProgressBar] = []
var _group_shown: String = ""
var _next_group_refresh: int = 0
var _sell_armed_until: int = 0

@onready var icon: TextureRect = %Icon
@onready var title_label: Label = %TitleLabel
@onready var status_label: Label = %StatusLabel
@onready var close_button: Button = %CloseButton
@onready var description_label: Label = %DescriptionLabel
@onready var meters: VBoxContainer = %Meters
@onready var stats: StatList = %Stats
@onready var mode_row: HBoxContainer = %ModeRow
@onready var mode_label: Label = %ModeLabel
@onready var mode_buttons: HBoxContainer = %ModeButtons
@onready var relay_section: VBoxContainer = %RelaySection
@onready var supply_button: Button = %SupplyButton
@onready var connections_scroll: ScrollContainer = %ConnectionsScroll
@onready var connections: VBoxContainer = %Connections
@onready var overdrive_button: Button = %OverdriveButton
@onready var group_section: VBoxContainer = %GroupSection
@onready var group_grid: GridContainer = %GroupGrid
@onready var group_label: Label = %GroupLabel
@onready var commands: HBoxContainer = %Commands
@onready var relocate_button: Button = %RelocateButton
@onready var sell_button: Button = %SellButton


func _ready() -> void:
	hide()
	close_button.icon = UiIcons.symbol(&"close")
	close_button.pressed.connect(close_pressed.emit)
	supply_button.pressed.connect(func() -> void: supply_mode_toggled.emit(_slots[0]))
	overdrive_button.pressed.connect(overdrive_toggled.emit)
	relocate_button.pressed.connect(relocate_pressed.emit)
	sell_button.pressed.connect(_on_sell)


## Hands down where building state is read from.
func setup(buildings: Buildings) -> void:
	_buildings = buildings


## Shows [param slots] (BuildController's selection; [Network.CORE] for the core), or hides
## for none. [param refund] is what selling them would return.
func show_selection(slots: Array[int], refund: int) -> void:
	_slots = slots
	_refund = refund
	_sell_armed_until = 0
	_connections_shown = ""
	_group_shown = ""
	_next_group_refresh = 0
	visible = not slots.is_empty()
	_refresh()


func _process(_delta: float) -> void:
	if visible:
		_refresh()


func _refresh() -> void:
	if _buildings == null or _slots.is_empty():
		return
	if _slots.size() == 1:
		_show_one(_buildings.info(_slots[0]))
	elif Time.get_ticks_msec() >= _next_group_refresh:
		_next_group_refresh = Time.get_ticks_msec() + GROUP_REFRESH_MSEC
		_show_group(_buildings.infos(_slots))
	elif _sell_armed_until > 0:
		_show_sell(_slots.size())


func _show_one(info: BuildingInfo) -> void:
	if info == null:
		hide() # Sold.
		return
	icon.texture = UiIcons.symbol(&"core") if info.is_core else UiIcons.building(info.kind)
	title_label.text = info.title
	_show_status(info.status(), info.severity())
	description_label.text = info.description
	description_label.show()
	var rows: Array[Array] = InspectorText.meters(info)
	_show_meters(rows)
	stats.show_rows(InspectorText.stats(info))
	mode_row.visible = info.has_mode
	if info.has_mode:
		_mode_targets = [info.slot]
		mode_label.text = "Mode"
		_show_modes(info.mode_names, info.mode)
	relay_section.visible = info.is_relay
	if info.is_relay:
		supply_button.text = "Supply: %s" % info.supply_mode
		_show_connections(info)
	overdrive_button.visible = info.has_overdrive
	if info.has_overdrive:
		overdrive_button.set_pressed_no_signal(info.overdrive)
		overdrive_button.text = "Overdrive: %s" % ("on" if info.overdrive else "off")
		overdrive_button.tooltip_text = info.overdrive_note
	group_section.hide()
	commands.visible = not info.is_core
	relocate_button.text = "Relocate"
	_show_sell(1)


func _show_group(infos: Array[BuildingInfo]) -> void:
	if infos.is_empty():
		hide()
		return
	var summary: SelectionSummary = SelectionSummary.of(infos)
	icon.texture = UiIcons.building(summary.kinds.keys()[0]) if summary.kinds.size() == 1 else UiIcons.symbol(&"build")
	title_label.text = "%d selected" % summary.total
	var trouble: bool = summary.ruins + summary.dark + summary.disconnected > 0
	var worry: bool = summary.blueprints + summary.damaged + summary.low_ammo > 0
	_show_status("%d kinds" % summary.kinds.size() if summary.kinds.size() > 1 else BuildingCatalog.NAMES[summary.kinds.keys()[0]],
		BuildingInfo.Severity.DANGER if trouble else (BuildingInfo.Severity.WARNING if worry else BuildingInfo.Severity.OK))
	description_label.hide()
	_show_meters([])
	stats.show_rows([])
	relay_section.hide()
	overdrive_button.hide()
	group_section.show()
	_show_kinds(summary)
	group_label.text = "\n".join(InspectorText.group_lines(summary))
	_mode_targets = []
	var names: PackedStringArray = PackedStringArray()
	for info: BuildingInfo in infos:
		if info.has_mode:
			_mode_targets.append(info.slot)
			names = info.mode_names
	mode_row.visible = not _mode_targets.is_empty()
	if mode_row.visible:
		mode_label.text = "Mode (%d)" % _mode_targets.size() if summary.shared_mode() >= 0 else "Mixed (%d)" % _mode_targets.size()
		_show_modes(names, summary.shared_mode())
	commands.show()
	relocate_button.text = "Relocate all"
	_show_sell(summary.total)


func _show_status(text: String, severity: BuildingInfo.Severity) -> void:
	status_label.text = text
	var token: StringName = [&"secondary_text", &"warning", &"danger"][severity]
	status_label.add_theme_color_override(&"font_color", get_theme_color(token, &"UiTokens"))


func _show_meters(rows: Array[Array]) -> void:
	while _meters.size() < rows.size():
		var meter: MeterRow = METER_SCENE.instantiate()
		meters.add_child(meter)
		_meters.append(meter)
	for i: int in _meters.size():
		_meters[i].visible = i < rows.size()
		if i < rows.size():
			var row: Array = rows[i]
			_meters[i].show_meter(row[0], row[1], row[2], row[3])
	meters.visible = not rows.is_empty()


# One toggle per mode, the current one lit (none when [param current] is -1: mixed).
func _show_modes(names: PackedStringArray, current: int) -> void:
	if _mode_buttons.size() != names.size():
		for button: Button in _mode_buttons:
			button.queue_free()
		_mode_buttons.clear()
		for i: int in names.size():
			var button: Button = Button.new()
			button.toggle_mode = true
			button.focus_mode = Control.FOCUS_NONE
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			button.add_theme_font_size_override(&"font_size", 12)
			button.tooltip_text = "%s (T cycles the modes)" % Buildings.EXTRACTOR_MODE_DESCRIPTIONS[i] \
				if i < Buildings.EXTRACTOR_MODE_DESCRIPTIONS.size() else ""
			button.pressed.connect(func() -> void: mode_set.emit(_mode_targets.duplicate(), i))
			mode_buttons.add_child(button)
			_mode_buttons.append(button)
	for i: int in names.size():
		_mode_buttons[i].text = names[i]
		_mode_buttons[i].set_pressed_no_signal(i == current)


# One row per connection, in serving order: name and state, a load bar, buttons to serve it
# earlier or later. Rebuilt only when the rows change; the load bars update in place.
func _show_connections(info: BuildingInfo) -> void:
	var key: String = ""
	for row: Dictionary in info.connections:
		key += "%d:%s:%s:%s;" % [row["id"], row["built"], row["relays"], row["waiting"]]
	if key != _connections_shown:
		_connections_shown = key
		_build_connections(info)
	for i: int in mini(_load_bars.size(), info.connections.size()):
		_load_bars[i].value = info.connections[i]["load"]


func _build_connections(info: BuildingInfo) -> void:
	for child: Node in connections.get_children():
		child.queue_free()
	_load_bars.clear()
	var rows: Array[Dictionary] = info.connections
	if rows.is_empty():
		var empty: Label = Label.new()
		empty.text = "Nothing connected"
		empty.add_theme_font_size_override(&"font_size", 12)
		connections.add_child(empty)
	for i: int in rows.size():
		var row: Dictionary = rows[i]
		var line: HBoxContainer = HBoxContainer.new()
		var label: Label = Label.new()
		var text: String = "%d. %s" % [i + 1, row["title"]]
		if row["relays"] >= 0:
			text += " (%d)" % row["relays"]
		elif not row["built"]:
			text += " · blueprint"
		if row["waiting"]:
			text += " · waiting"
		label.text = text
		label.clip_text = true
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.add_theme_font_size_override(&"font_size", 12)
		line.add_child(label)
		var load_bar: ProgressBar = ProgressBar.new()
		load_bar.max_value = 1.0
		load_bar.show_percentage = false
		load_bar.custom_minimum_size = Vector2(36, 6)
		load_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		load_bar.tooltip_text = "How busy the link to it is"
		line.add_child(load_bar)
		_load_bars.append(load_bar)
		line.add_child(_order_button(true, row["id"], i > 0))
		line.add_child(_order_button(false, row["id"], i < rows.size() - 1))
		connections.add_child(line)
	connections_scroll.custom_minimum_size.y = minf(maxi(rows.size(), 1) * CONNECTION_ROW_HEIGHT, MAX_CONNECTIONS_HEIGHT)


func _order_button(earlier: bool, id: int, enabled: bool) -> Button:
	var button: Button = Button.new()
	button.text = "▲" if earlier else "▼"
	button.focus_mode = Control.FOCUS_NONE
	button.disabled = not enabled
	button.add_theme_font_size_override(&"font_size", 10)
	button.tooltip_text = "Serve earlier" if earlier else "Serve later"
	button.pressed.connect(func() -> void: connection_moved.emit(_slots[0], id, -1 if earlier else 1))
	return button


# A button per kind in the selection with its icon and count; clicking keeps only that kind.
func _show_kinds(summary: SelectionSummary) -> void:
	var key: String = str(summary.kinds)
	if key == _group_shown:
		return
	_group_shown = key
	for child: Node in group_grid.get_children():
		child.queue_free()
	for kind: int in summary.kinds:
		var button: Button = Button.new()
		button.icon = UiIcons.building(kind, 2)
		button.text = str(summary.kinds[kind])
		button.focus_mode = Control.FOCUS_NONE
		button.tooltip_text = "%d %s · click to keep only these" % [summary.kinds[kind], BuildingCatalog.NAMES[kind].to_lower()]
		button.pressed.connect(narrow_pressed.emit.bind(kind))
		group_grid.add_child(button)


func _show_sell(count: int) -> void:
	if _sell_armed_until > 0 and Time.get_ticks_msec() > _sell_armed_until:
		_sell_armed_until = 0
	if _sell_armed_until > 0:
		sell_button.text = "Confirm: sell %d" % count
		sell_button.add_theme_color_override(&"font_color", get_theme_color(&"danger", &"UiTokens"))
	else:
		sell_button.text = "Sell (+%d)" % _refund if count == 1 else "Sell %d (+%d)" % [count, _refund]
		sell_button.remove_theme_color_override(&"font_color")
	sell_button.tooltip_text = "Refunds the placement rubble (Del)" if count == 1 \
		else "Sells all %d; click twice to confirm (Del sells at once)" % count


# One building sells at once; a group needs a second click within SELL_CONFIRM_MSEC.
func _on_sell() -> void:
	if _slots.size() <= 1 or _sell_armed_until > 0:
		_sell_armed_until = 0
		sell_pressed.emit()
		return
	_sell_armed_until = Time.get_ticks_msec() + SELL_CONFIRM_MSEC
	_show_sell(_slots.size())
