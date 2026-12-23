class_name Inspector
extends PanelContainer
## The selection inspector above the management grid. One building (or the core): icon, name,
## status, meters (health when damaged, ammo, build progress, stores, XP), stats, and the
## controls the building has (the core's overdrive, a refinery's element), then Relocate and
## Sell. Several buildings: a button per kind with its count (click to keep only that kind), the
## trouble among them, Relocate, and Sell with a second click to confirm. Everything is
## composed from BuildingInfo's capability flags; nothing here knows building kinds.

signal overdrive_toggled
## The player picked [param element] (ElementCatalog id) for the refinery in [param slot].
signal element_chosen(slot: int, element: int)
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

var _buildings: Buildings
var _slots: Array[int] = []
var _refund: int = 0
var _meters: Array[MeterRow] = []
# What the group buttons show now: they are rebuilt only when it changes (rebuilding every
# frame would swallow clicks).
var _group_shown: String = ""
var _next_group_refresh: int = 0
var _sell_armed_until: int = 0
# Element id -> its button in the element row (made once in _ready).
var _element_buttons: Dictionary[int, Button] = {}

@onready var icon: TextureRect = %Icon
@onready var title_label: Label = %TitleLabel
@onready var status_label: Label = %StatusLabel
@onready var close_button: Button = %CloseButton
@onready var description_label: Label = %DescriptionLabel
@onready var meters: VBoxContainer = %Meters
@onready var stats: StatList = %Stats
@onready var overdrive_button: Button = %OverdriveButton
@onready var element_row: HBoxContainer = %ElementRow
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
	overdrive_button.pressed.connect(overdrive_toggled.emit)
	relocate_button.pressed.connect(relocate_pressed.emit)
	sell_button.pressed.connect(_on_sell)
	_build_element_buttons()


# One toggle button per element a refinery can make; a ButtonGroup keeps one pressed.
func _build_element_buttons() -> void:
	var group: ButtonGroup = ButtonGroup.new()
	for element: int in ElementCatalog.AMMO:
		var button: Button = Button.new()
		button.toggle_mode = true
		button.button_group = group
		button.focus_mode = Control.FOCUS_NONE
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.text = ElementCatalog.AMMO_NAMES[element]
		button.tooltip_text = "%s ammo: %s" % [ElementCatalog.AMMO_NAMES[element],
			ElementCatalog.AMMO_EFFECTS[element]]
		button.add_theme_color_override(&"font_color", ElementCatalog.AMMO_COLORS[element])
		button.add_theme_color_override(&"font_pressed_color", ElementCatalog.AMMO_COLORS[element])
		button.pressed.connect(func() -> void: element_chosen.emit(_slots[0], element))
		element_row.add_child(button)
		_element_buttons[element] = button


## Hands down where building state is read from.
func setup(buildings: Buildings) -> void:
	_buildings = buildings


## Shows [param slots] (BuildController's selection; [Network.CORE] for the core), or hides
## for none. [param refund] is what selling them would return.
func show_selection(slots: Array[int], refund: int) -> void:
	_slots = slots
	_refund = refund
	_sell_armed_until = 0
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
	overdrive_button.visible = info.has_overdrive
	if info.has_overdrive:
		overdrive_button.set_pressed_no_signal(info.overdrive)
		overdrive_button.text = "Overdrive: %s" % ("on" if info.overdrive else "off")
		overdrive_button.tooltip_text = info.overdrive_note
	element_row.visible = info.has_element
	if info.has_element:
		for element: int in _element_buttons:
			_element_buttons[element].set_pressed_no_signal(element == info.element)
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
	overdrive_button.hide()
	element_row.hide()
	group_section.show()
	_show_kinds(summary)
	group_label.text = "\n".join(InspectorText.group_lines(summary))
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
