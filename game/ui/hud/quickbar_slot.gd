class_name QuickbarSlot
extends Button
## One quickbar slot: a tool's icon with its key in the corner and its rubble price below, or
## empty. Pressed (amber) while its tool is selected; greyed out while locked; the price turns
## red when the rubble isn't there. Drag a tool onto it (from the build catalog or another slot)
## to assign it; right click clears it. The Quickbar applies the change.

## A tool was dropped here: [param data] holds "quickbar_tool", and "row" and "index" when it
## came from another slot (then the two swap).
signal dropped(row: int, index: int, data: Dictionary)
## The player right-clicked this slot to empty it.
signal cleared(row: int, index: int)

const EMPTY_TEXT: String = "Empty slot\nDrag a tool here from the Build catalog (C) or another slot."
## A drag's data carries this key (see BuildCatalog and _get_drag_data).
const DRAG_KEY: String = "quickbar_tool"

var tool_id: int = QuickbarLayout.EMPTY
var row: int = 0
var index: int = 0
var price: int = 0
var locked: bool = false

@onready var picture: TextureRect = %Picture
@onready var key_label: Label = %KeyLabel
@onready var price_label: Label = %PriceLabel


## Shows [param id] (or QuickbarLayout.EMPTY) with [param key_text] in the corner.
func setup(id: int, key_text: String) -> void:
	tool_id = id
	var empty: bool = id == QuickbarLayout.EMPTY
	picture.texture = null if empty else UiContent.tool_icon(id)
	key_label.text = key_text
	price_label.visible = UiContent.is_building(id)
	self_modulate.a = 0.45 if empty else 1.0
	if empty:
		locked = false
		disabled = false
		picture.modulate.a = 1.0
	_refresh_tooltip()


func set_price(rubble: int) -> void:
	price = rubble
	price_label.text = str(rubble)
	_refresh_tooltip()


func set_locked(on: bool) -> void:
	locked = on
	disabled = on
	picture.modulate.a = 0.35 if on else 1.0
	_refresh_tooltip()


## Colors the price by whether [param rubble] covers it.
func set_budget(rubble: int) -> void:
	if not price_label.visible:
		return
	var token: StringName = &"secondary_text" if rubble >= price else &"danger"
	price_label.add_theme_color_override(&"font_color", get_theme_color(token, &"UiTokens"))


func _refresh_tooltip() -> void:
	if tool_id == QuickbarLayout.EMPTY:
		tooltip_text = EMPTY_TEXT
		return
	var key: String = "Key: %s" % key_label.text if key_label.text != "" else "Key: switch rows with Tab"
	tooltip_text = "%s\n%s · drag to move, right click to clear" % [UiContent.tool_description(tool_id, price, locked), key]


## Godot drag and drop: dragging a filled slot carries its tool to another slot.
func _get_drag_data(_at: Vector2) -> Variant:
	if tool_id == QuickbarLayout.EMPTY:
		return null
	var preview: TextureRect = TextureRect.new()
	preview.texture = picture.texture
	preview.modulate.a = 0.8
	set_drag_preview(preview)
	return {DRAG_KEY: tool_id, "row": row, "index": index}


func _can_drop_data(_at: Vector2, data: Variant) -> bool:
	return data is Dictionary and (data as Dictionary).has(DRAG_KEY)


func _drop_data(_at: Vector2, data: Variant) -> void:
	dropped.emit(row, index, data)


func _gui_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_RIGHT and tool_id != QuickbarLayout.EMPTY:
		cleared.emit(row, index)
		accept_event() # Not a world "cancel".
