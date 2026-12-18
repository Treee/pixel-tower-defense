class_name Quickbar
extends PanelContainer
## The bottom-center tool bar: QuickbarLayout.ROWS rows of slots (row 1 at the bottom), one row
## active: the number keys pick its slots and only it shows key labels. Tab or a row's number
## button switches rows. Tools are assigned by dragging them onto a slot (from the build
## catalog or another slot, which swaps them) and cleared by right click; the layout is kept
## in Preferences by Hud. Shows prices, locks and which tool is selected; reports with signals.

## The player clicked a slot holding [param tool_id].
signal tool_selected(tool_id: int)
## The active row or its tools changed: [param tools] per slot, for the number keys.
signal layout_changed(tools: Array[int])
## The player changed which tools sit where (to be saved).
signal edited

const SLOT_SCENE: PackedScene = preload("res://game/ui/hud/quickbar_slot.tscn")

var layout: QuickbarLayout = QuickbarLayout.new()
var _slots: Array[Array] = [] # Per row, its QuickbarSlots.
var _row_buttons: Array[Button] = []
var _prices: Dictionary[int, int] = {}
var _locked: Dictionary[int, bool] = {}
var _budget: int = 0
var _selected: int = BuildController.TOOL_NONE

@onready var rows: VBoxContainer = %Rows


func _ready() -> void:
	for tool_id: int in UiContent.tool_ids():
		if UiContent.is_building(tool_id):
			_prices[tool_id] = BuildingCatalog.RUBBLE_COSTS[tool_id]
	for row: int in QuickbarLayout.ROWS:
		var line: HBoxContainer = HBoxContainer.new()
		line.name = "Row%d" % (row + 1)
		line.add_theme_constant_override(&"separation", 4)
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rows.add_child(line)
		rows.move_child(line, 0) # Row 1 at the bottom, later rows above it.
		var row_button: Button = Button.new()
		row_button.text = str(row + 1)
		row_button.toggle_mode = true
		row_button.focus_mode = Control.FOCUS_NONE
		row_button.custom_minimum_size = Vector2(18, 0)
		row_button.add_theme_font_size_override(&"font_size", 11)
		row_button.tooltip_text = "Row %d: the number keys pick its slots (Tab switches rows)" % (row + 1)
		row_button.pressed.connect(set_active_row.bind(row))
		line.add_child(row_button)
		_row_buttons.append(row_button)
		var row_slots: Array[QuickbarSlot] = []
		for index: int in QuickbarLayout.ROW_SIZE:
			var slot: QuickbarSlot = SLOT_SCENE.instantiate()
			slot.name = "Slot%d_%d" % [row + 1, index + 1]
			line.add_child(slot)
			slot.row = row
			slot.index = index
			slot.pressed.connect(_on_slot_pressed.bind(row, index))
			slot.dropped.connect(_on_dropped)
			slot.cleared.connect(_on_cleared)
			row_slots.append(slot)
		_slots.append(row_slots)
	_refresh()


## Takes a saved layout (Preferences.quickbar; empty keeps the default).
func load_names(saved: Array) -> void:
	if not saved.is_empty():
		layout.from_names(saved)
	_refresh()
	layout_changed.emit(layout.active_tools())


## The layout by tool names, for Preferences.
func names() -> Array[PackedStringArray]:
	return layout.to_names()


## Back to the default layout.
func reset_layout() -> void:
	layout.reset()
	_changed(true)


func next_row() -> void:
	set_active_row((layout.active_row + 1) % QuickbarLayout.ROWS)


func set_active_row(row: int) -> void:
	layout.active_row = row
	_changed(false)


## The active row's tools, slot by slot.
func active_tools() -> Array[int]:
	return layout.active_tools()


func slot_at(row: int, index: int) -> QuickbarSlot:
	return _slots[row][index]


## Greys out the slots of building [param kind] while it is locked.
func set_tool_locked(kind: int, locked: bool) -> void:
	_locked[kind] = locked
	_refresh()


## What placing a [param kind] costs now in rubble (a generator's price rises).
func show_tool_cost(kind: int, rubble: int) -> void:
	if _prices.get(kind, -1) != rubble:
		_prices[kind] = rubble
		_refresh()


## The rubble on hand, for coloring prices.
func set_budget(rubble: int) -> void:
	if rubble == _budget:
		return
	_budget = rubble
	for row_slots: Array in _slots:
		for slot: QuickbarSlot in row_slots:
			slot.set_budget(rubble)


## Shows [param tool_id] as selected (also when it was chosen by key); TOOL_NONE clears it.
func select_tool(tool_id: int) -> void:
	_selected = tool_id
	for row_slots: Array in _slots:
		for slot: QuickbarSlot in row_slots:
			slot.set_pressed_no_signal(slot.tool_id != QuickbarLayout.EMPTY and slot.tool_id == tool_id)


func _on_slot_pressed(row: int, index: int) -> void:
	var tool_id: int = layout.tool_at(row, index)
	if tool_id != QuickbarLayout.EMPTY:
		tool_selected.emit(tool_id)
	select_tool(_selected) # The pressed look follows the real tool, not the click.


func _on_dropped(row: int, index: int, data: Dictionary) -> void:
	if data.has("row"):
		layout.swap(data["row"], data["index"], row, index)
	else:
		layout.set_tool(row, index, data[QuickbarSlot.DRAG_KEY])
	_changed(true)


func _on_cleared(row: int, index: int) -> void:
	layout.set_tool(row, index, QuickbarLayout.EMPTY)
	_changed(true)


func _changed(was_edited: bool) -> void:
	_refresh()
	layout_changed.emit(layout.active_tools())
	if was_edited:
		edited.emit()


func _refresh() -> void:
	if _slots.is_empty():
		return
	for row: int in QuickbarLayout.ROWS:
		var active: bool = row == layout.active_row
		_row_buttons[row].set_pressed_no_signal(active)
		for index: int in QuickbarLayout.ROW_SIZE:
			var slot: QuickbarSlot = _slots[row][index]
			var tool_id: int = layout.tool_at(row, index)
			slot.setup(tool_id, str(BuildController.key_of(index)) if active else "")
			slot.modulate.a = 1.0 if active else 0.7
			if tool_id != QuickbarLayout.EMPTY:
				slot.set_locked(_locked.get(tool_id, false))
				if _prices.has(tool_id):
					slot.set_price(_prices[tool_id])
				slot.set_budget(_budget)
	select_tool(_selected)
