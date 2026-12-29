class_name TechWindow
extends Control
## The centered tech tree window (T, the points under the kill count, or the game-over panel): what
## tech points can buy for every run from now on. One TechRow per TechCatalog track. The game keeps
## running behind it. Buying sends buy_pressed; levels and points come from LifetimeProgress.

signal buy_pressed(track: TechCatalog.Track)

const ROW_SCENE: PackedScene = preload("res://game/ui/tech_row.tscn")

var _lifetime: LifetimeProgress
var _rows: Array[TechRow] = []

@onready var close_button: Button = %CloseButton
@onready var points_icon: TextureRect = %PointsIcon
@onready var points_label: Label = %PointsLabel
@onready var track_rows: VBoxContainer = %TrackRows


func _ready() -> void:
	hide()
	close_button.icon = UiIcons.symbol(&"close")
	close_button.pressed.connect(close)
	points_icon.texture = UiIcons.symbol(&"tech", 2, get_theme_color(&"selection", &"UiTokens"))
	for track: TechCatalog.Track in TechCatalog.Track.values():
		var row: TechRow = ROW_SCENE.instantiate()
		track_rows.add_child(row)
		row.setup(track)
		row.buy_pressed.connect(buy_pressed.emit)
		_rows.append(row)


## Hands down where levels and points are read from. Without it (tests, tools) it never opens.
func setup(lifetime: LifetimeProgress) -> void:
	_lifetime = lifetime
	_lifetime.totals_changed.connect(_refresh.unbind(2))
	_lifetime.tech_changed.connect(_refresh.unbind(2))


func toggle() -> void:
	if visible:
		close()
	else:
		open()


func open() -> void:
	if _lifetime == null:
		return
	show()
	_refresh()


func close() -> void:
	hide()


func _refresh() -> void:
	if not visible:
		return
	var points: int = _lifetime.points()
	points_label.text = "%s tech points" % UiContent.grouped_number(points)
	for row: TechRow in _rows:
		row.show_state(_lifetime.tech_level(row.track), points)
