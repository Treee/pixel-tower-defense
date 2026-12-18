class_name AlertStrip
extends VBoxContainer
## Icon-only alerts under the core and resources (AlertBoard decides what is shown). Each icon
## is tinted by urgency and shows a count; hover for the details, click for a list of what it
## covers with Locate buttons (the camera moves only when you press one). Closes its list on
## Esc (through Hud) or when the alert clears.

## The player asked to look at [param at] (a world position).
signal locate_requested(at: Vector2)

const SEVERITY_TOKENS: Array[StringName] = [&"secondary_text", &"warning", &"danger"]
## Entries listed in an icon's tooltip; the list shows all that are kept.
const TOOLTIP_ENTRIES: int = 5
const LIST_HEIGHT: float = 220.0

var _shown: String = ""
var _open_id: StringName = &""
var _list_shown: String = ""
var _alerts: Array[AlertBoard.Alert] = []

@onready var icons: HBoxContainer = %Icons
@onready var list_panel: PanelContainer = %ListPanel
@onready var list_title: Label = %ListTitle
@onready var list_close: Button = %ListClose
@onready var list_scroll: ScrollContainer = %ListScroll
@onready var list: VBoxContainer = %List


func _ready() -> void:
	list_panel.hide()
	list_close.icon = UiIcons.symbol(&"close")
	list_close.pressed.connect(close_list)


func show_alerts(alerts: Array[AlertBoard.Alert]) -> void:
	_alerts = alerts
	var key: String = ""
	for alert: AlertBoard.Alert in alerts:
		key += "%s:%d:%d:%s;" % [alert.id, alert.count, alert.severity, alert.title]
	if key != _shown:
		_shown = key
		_build_icons()
	if _open_id != &"":
		_show_list()


## Closes the list; false if it wasn't open.
func close_list() -> bool:
	if not list_panel.visible:
		return false
	_open_id = &""
	list_panel.hide()
	return true


func _build_icons() -> void:
	for child: Node in icons.get_children():
		child.queue_free()
	for alert: AlertBoard.Alert in _alerts:
		var button: Button = Button.new()
		button.focus_mode = Control.FOCUS_NONE
		button.icon = UiIcons.symbol(alert.symbol, 2, get_theme_color(SEVERITY_TOKENS[alert.severity], &"UiTokens"))
		button.text = str(alert.count) if alert.count > 1 else ""
		button.add_theme_font_size_override(&"font_size", 12)
		button.tooltip_text = _tooltip(alert)
		var id: StringName = alert.id
		button.pressed.connect(func() -> void: _toggle(id))
		icons.add_child(button)
	visible = not _alerts.is_empty()


static func _tooltip(alert: AlertBoard.Alert) -> String:
	var lines: PackedStringArray = [alert.title]
	for i: int in mini(alert.entries.size(), TOOLTIP_ENTRIES):
		lines.append("  " + str(alert.entries[i]["text"]))
	if alert.count > TOOLTIP_ENTRIES:
		lines.append("  …")
	lines.append("Click for the list")
	return "\n".join(lines)


func _toggle(id: StringName) -> void:
	if _open_id == id:
		close_list()
		return
	_open_id = id
	_list_shown = ""
	_show_list()


func _show_list() -> void:
	var alert: AlertBoard.Alert = null
	for candidate: AlertBoard.Alert in _alerts:
		if candidate.id == _open_id:
			alert = candidate
	if alert == null:
		close_list() # It cleared.
		return
	list_panel.show()
	list_title.text = alert.title
	var key: String = str(alert.entries)
	if key == _list_shown:
		return
	_list_shown = key
	for child: Node in list.get_children():
		child.queue_free()
	for entry: Dictionary in alert.entries:
		var row: HBoxContainer = HBoxContainer.new()
		var label: Label = Label.new()
		label.text = entry["text"]
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.add_theme_font_size_override(&"font_size", 12)
		row.add_child(label)
		if entry.has("at"):
			var locate: Button = Button.new()
			locate.text = "Locate"
			locate.focus_mode = Control.FOCUS_NONE
			locate.add_theme_font_size_override(&"font_size", 12)
			locate.pressed.connect(locate_requested.emit.bind(entry["at"]))
			row.add_child(locate)
		list.add_child(row)
	if alert.count > alert.entries.size():
		var more: Label = Label.new()
		more.text = "and %d more" % (alert.count - alert.entries.size())
		more.add_theme_font_size_override(&"font_size", 12)
		more.add_theme_color_override(&"font_color", get_theme_color(&"secondary_text", &"UiTokens"))
		list.add_child(more)
	list_scroll.custom_minimum_size.y = minf(alert.entries.size() * 26.0 + 4.0, LIST_HEIGHT)
