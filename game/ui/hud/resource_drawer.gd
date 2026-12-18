class_name ResourceDrawer
extends PanelContainer
## The resources drawer, opening upward above the management grid: every resource with its
## amount, cap, gauge and net rate, and a pin choosing whether the HUD shows it. Built from the
## content list (new resources show up without scene edits); a search narrows it once the list
## is long. Shows what Hud hands it; pins are saved in Preferences.

signal pin_toggled(resource: int, on: bool)

const ROW_SCENE: PackedScene = preload("res://game/ui/hud/resource_row.tscn")
## The search field shows from this many resources on.
const SEARCH_FROM: int = 8

var _rows: Dictionary[int, ResourceRow] = {}

@onready var search: LineEdit = %Search
@onready var close_button: Button = %CloseButton
@onready var list: VBoxContainer = %List


func _ready() -> void:
	hide()
	close_button.icon = UiIcons.symbol(&"close")
	search.visible = UiContent.resource_ids().size() >= SEARCH_FROM
	search.text_changed.connect(_apply_filter)
	close_button.pressed.connect(close)


## Builds a row per resource, pinned as [param pinned] says.
func setup(pinned: Array[int]) -> void:
	for resource: int in UiContent.resource_ids():
		var row: ResourceRow = ROW_SCENE.instantiate()
		list.add_child(row)
		row.setup(resource, pinned.has(resource))
		row.pin_toggled.connect(pin_toggled.emit)
		_rows[resource] = row


## Brings the pin boxes in line with the pinned resources.
func show_pinned(pinned: Array[int]) -> void:
	for resource: int in _rows:
		_rows[resource].show_pinned(resource in pinned)


func open() -> void:
	show()


func close() -> void:
	hide()
	search.release_focus()


## Shows one resource (only while open; the HUD sends this often).
func show_resource(resource: int, amount: int, cap: int, losing: bool, net: float, tooltip: String) -> void:
	if visible and _rows.has(resource):
		_rows[resource].show_amount(amount, cap, losing, net, tooltip)


func _apply_filter(text: String) -> void:
	var needle: String = text.strip_edges().to_lower()
	for resource: int in _rows:
		_rows[resource].visible = needle.is_empty() or UiContent.resource_name(resource).to_lower().contains(needle)
