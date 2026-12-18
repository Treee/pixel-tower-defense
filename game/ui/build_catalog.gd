class_name BuildCatalog
extends Control
## The centered build catalog: every building and tool as a tile, filtered by category and a
## search, built from the content list (new buildings show up without scene edits). Clicking a
## tile picks that tool and closes the window; dragging one onto a quickbar slot puts it there. Locked tiles say why; prices turn red when the
## rubble isn't there. Gameplay keeps running while it is open.

signal tool_selected(tool_id: int)

const ALL: String = "All"
const TILE_SIZE: Vector2 = Vector2(96, 76)

var _category: String = ALL
var _tiles: Dictionary[int, Button] = {}
var _prices: Dictionary[int, int] = {}
var _locked: Dictionary[int, bool] = {}
var _budget: int = 0

@onready var search: LineEdit = %Search
@onready var close_button: Button = %CloseButton
@onready var categories: VBoxContainer = %Categories
@onready var tiles: GridContainer = %Tiles


func _ready() -> void:
	hide()
	close_button.icon = UiIcons.symbol(&"close")
	close_button.pressed.connect(close)
	search.text_changed.connect(func(_text: String) -> void: _apply_filter())
	var group: ButtonGroup = ButtonGroup.new()
	for category: String in [ALL] + Array(UiContent.TOOL_CATEGORIES):
		var count: int = 0
		for tool_id: int in UiContent.tool_ids():
			if category == ALL or UiContent.tool_category(tool_id) == category:
				count += 1
		if count == 0:
			continue
		var button: Button = Button.new()
		button.name = category + "Category"
		button.text = "%s (%d)" % [category, count]
		button.toggle_mode = true
		button.button_group = group
		button.focus_mode = Control.FOCUS_NONE
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.button_pressed = category == ALL
		button.pressed.connect(func() -> void:
			_category = category
			_apply_filter())
		categories.add_child(button)
	for tool_id: int in UiContent.tool_ids():
		var tile: Button = Button.new()
		tile.name = UiContent.tool_name(tool_id) + "Tile"
		tile.custom_minimum_size = TILE_SIZE
		tile.focus_mode = Control.FOCUS_NONE
		tile.icon = UiContent.tool_icon(tool_id)
		tile.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tile.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		tile.pressed.connect(_pick.bind(tool_id))
		# Drag and drop handled here for the code-made tiles: a tile drags its tool to a
		# quickbar slot (QuickbarSlot accepts it).
		tile.set_drag_forwarding(_drag_tile.bind(tool_id), Callable(), Callable())
		tiles.add_child(tile)
		_tiles[tool_id] = tile
		if UiContent.is_building(tool_id):
			_prices[tool_id] = BuildingCatalog.RUBBLE_COSTS[tool_id]
		_refresh_tile(tool_id)


func toggle() -> void:
	if visible:
		close()
	else:
		open()


func open() -> void:
	show()
	search.grab_focus()
	search.select_all()


func close() -> void:
	hide()
	search.release_focus()


func set_tool_locked(kind: int, locked: bool) -> void:
	_locked[kind] = locked
	_refresh_tile(kind)


func show_tool_cost(kind: int, rubble: int) -> void:
	if _prices.get(kind, -1) != rubble:
		_prices[kind] = rubble
		_refresh_tile(kind)


func set_budget(rubble: int) -> void:
	if rubble != _budget:
		_budget = rubble
		if visible:
			for tool_id: int in _tiles:
				_refresh_tile(tool_id)


func _pick(tool_id: int) -> void:
	tool_selected.emit(tool_id)
	close()


func _refresh_tile(tool_id: int) -> void:
	if not _tiles.has(tool_id):
		return
	var tile: Button = _tiles[tool_id]
	var locked: bool = _locked.get(tool_id, false)
	var price: int = _prices.get(tool_id, 0)
	tile.text = UiContent.tool_name(tool_id)
	if UiContent.is_building(tool_id):
		tile.text += "\n%d" % price
	tile.disabled = locked
	var short: bool = UiContent.is_building(tool_id) and _budget < price
	if short and not locked:
		tile.add_theme_color_override(&"font_color", get_theme_color(&"danger", &"UiTokens"))
	else:
		tile.remove_theme_color_override(&"font_color")
	tile.tooltip_text = "%s\nDrag it onto a quickbar slot to give it a key." % UiContent.tool_description(tool_id, price, locked)


func _drag_tile(_at: Vector2, tool_id: int) -> Variant:
	var preview: TextureRect = TextureRect.new()
	preview.texture = UiContent.tool_icon(tool_id)
	preview.modulate.a = 0.8
	_tiles[tool_id].set_drag_preview(preview)
	return {QuickbarSlot.DRAG_KEY: tool_id}


func _apply_filter() -> void:
	var needle: String = search.text.strip_edges().to_lower()
	for tool_id: int in _tiles:
		var text: String = "%s %s %s" % [UiContent.tool_name(tool_id), UiContent.tool_category(tool_id),
			UiContent.tool_description(tool_id, 0, false)]
		_tiles[tool_id].visible = (_category == ALL or UiContent.tool_category(tool_id) == _category) \
			and (needle.is_empty() or text.to_lower().contains(needle))
