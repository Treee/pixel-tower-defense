class_name OverlayDrawer
extends PanelContainer
## The overlays drawer (M or the grid's Overlays button), opening upward above the management
## grid like the other drawers: a button per map layer (one shows at a time; press the shown one
## again for none), developer layers in their own section when there are any, the shown layer's
## legend, and whether picking a tool shows its layer. Shows what Hud hands it and reports
## clicks with signals; MapOverlays does the drawing.

## The player picked a layer by hand ("" for none).
signal layer_picked(id: StringName)
## The player switched "tools show their overlay" on or off.
signal follow_tool_toggled(on: bool)

var _buttons: Dictionary[StringName, Button] = {}
var _layers: Dictionary[StringName, OverlayLayer] = {}
var _group: ButtonGroup = ButtonGroup.new()
var _shown: OverlayLayer

@onready var close_button: Button = %CloseButton
@onready var player_list: VBoxContainer = %PlayerList
@onready var dev_label: Label = %DevLabel
@onready var dev_list: VBoxContainer = %DevList
@onready var legend: VBoxContainer = %Legend
@onready var legend_title: Label = %LegendTitle
@onready var ramp_row: HBoxContainer = %RampRow
@onready var ramp_low: Label = %RampLow
@onready var ramp_rect: TextureRect = %RampRect
@onready var ramp_high: Label = %RampHigh
@onready var keys_list: VBoxContainer = %KeysList
@onready var legend_hint: Label = %LegendHint
@onready var follow_tool_box: CheckBox = %FollowToolBox


func _ready() -> void:
	hide()
	close_button.icon = UiIcons.symbol(&"close")
	close_button.pressed.connect(close)
	_group.allow_unpress = true
	follow_tool_box.toggled.connect(follow_tool_toggled.emit)
	show_active(&"", &"")


## Builds a button per layer: player layers first, developer ones under their own heading.
func setup(layers: Array[OverlayLayer], follow_tool: bool) -> void:
	for overlay: OverlayLayer in layers:
		var button: Button = Button.new()
		button.text = overlay.title
		button.toggle_mode = true
		button.button_group = _group
		button.focus_mode = Control.FOCUS_NONE
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.tooltip_text = overlay.hint
		button.toggled.connect(_on_toggled.bind(overlay.id))
		(dev_list if overlay.dev else player_list).add_child(button)
		_buttons[overlay.id] = button
		_layers[overlay.id] = overlay
	dev_label.visible = dev_list.get_child_count() > 0
	dev_list.visible = dev_label.visible
	follow_tool_box.set_pressed_no_signal(follow_tool)


func open() -> void:
	show()


func close() -> void:
	hide()


## [param id] is shown now ("" for none); [param chosen] is the button pressed (the layer picked
## by hand, which a tool's layer covers while that tool is picked).
func show_active(id: StringName, chosen: StringName) -> void:
	for each: StringName in _buttons:
		_buttons[each].set_pressed_no_signal(each == chosen)
	var overlay: OverlayLayer = _layers.get(id)
	_shown = overlay
	legend.visible = overlay != null
	if overlay == null:
		return
	legend_title.text = overlay.title + ("" if id == chosen else " (from the tool)")
	ramp_row.visible = overlay.ramp != null
	if overlay.ramp != null:
		var texture: GradientTexture1D = GradientTexture1D.new()
		texture.gradient = overlay.ramp
		ramp_rect.texture = texture
		ramp_low.text = overlay.legend_low
		ramp_high.text = overlay.legend_high
	for child: Node in keys_list.get_children():
		child.queue_free()
	for key: Dictionary in overlay.keys:
		var row: HBoxContainer = HBoxContainer.new()
		var swatch: Control = _swatch(key)
		swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var label: Label = Label.new()
		label.text = key.text
		label.add_theme_font_size_override(&"font_size", 12)
		row.add_child(swatch)
		row.add_child(label)
		keys_list.add_child(row)
	legend_hint.text = overlay.hint


# A legend row's square: its color, or its picture for a pattern.
static func _swatch(key: Dictionary) -> Control:
	if key.has("picture"):
		var picture: TextureRect = TextureRect.new()
		picture.texture = key.picture
		return picture
	var square: ColorRect = ColorRect.new()
	square.custom_minimum_size = Vector2(12, 12)
	square.color = Color(key.color, 1.0)
	return square


# The legend's ends change as the field is read again (Firepower's top DPS).
func _process(_delta: float) -> void:
	if visible and _shown != null and _shown.ramp != null:
		ramp_low.text = _shown.legend_low
		ramp_high.text = _shown.legend_high


func _on_toggled(on: bool, id: StringName) -> void:
	if on:
		layer_picked.emit(id)
	elif _group.get_pressed_button() == null:
		layer_picked.emit(&"")
