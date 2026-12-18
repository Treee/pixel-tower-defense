class_name StatisticsWindow
extends Control
## The centered statistics window (I): measured numbers only, in three tabs. Waves: what each
## wave brought, cost and earned (the wave log). Economy: every resource's income and uses per
## source right now (the same flows as the resource tooltips). Network: buildings, build power,
## packets, queues and the busiest links. Refreshed once a second while open; the game keeps
## running.

const REFRESH_SECONDS: float = 1.0
const WAVES_SHOWN: int = 40
const FONT_SIZE: int = 12

var _wave_log: WaveLog
var _buildings: Buildings
# Hud's latest show_resource values per resource (shared, so always current).
var _resources: Dictionary[int, Array] = {}
var _next_refresh_msec: int = 0

@onready var close_button: Button = %CloseButton
@onready var wave_table: GridContainer = %WaveTable
@onready var economy_table: GridContainer = %EconomyTable
@onready var network_table: GridContainer = %NetworkTable


func _ready() -> void:
	hide()
	close_button.icon = UiIcons.symbol(&"close")
	close_button.pressed.connect(close)
	wave_table.columns = StatisticsText.WAVE_HEADERS.size()


## Hands down where the numbers come from. [param resources]: Hud's latest values per resource
## ([amount, cap, sources, net, trend, limits]), kept by reference.
func setup(wave_log: WaveLog, buildings: Buildings, resources: Dictionary[int, Array]) -> void:
	_wave_log = wave_log
	_buildings = buildings
	_resources = resources


func toggle() -> void:
	if visible:
		close()
	else:
		open()


func open() -> void:
	show()
	refresh()


func close() -> void:
	hide()


func _process(_delta: float) -> void:
	if visible and Time.get_ticks_msec() >= _next_refresh_msec: # Real time: also while paused.
		refresh()


func refresh() -> void:
	_next_refresh_msec = Time.get_ticks_msec() + roundi(REFRESH_SECONDS * 1000.0)
	var wave_rows: Array[PackedStringArray] = [StatisticsText.WAVE_HEADERS]
	if _wave_log != null:
		wave_rows.append_array(StatisticsText.wave_rows(_wave_log.records, WAVES_SHOWN))
	_fill(wave_table, wave_rows, true)
	var economy_rows: Array[PackedStringArray] = []
	for resource: int in UiContent.resource_ids():
		if _resources.has(resource):
			var last: Array = _resources[resource]
			economy_rows.append_array(StatisticsText.economy_rows(UiContent.resource_name(resource), last[0], last[1],
				UiContent.is_capped(resource), last[2], last[3]))
	_fill(economy_table, economy_rows, false)
	if _buildings != null:
		_fill(network_table, StatisticsText.network_rows(_buildings.network_stats()), false)


# Rewrites [param table]'s labels from [param rows] (reusing labels; the first row is a header
# when [param header]). Rows with an empty first cell are details, shown dimmer.
func _fill(table: GridContainer, rows: Array[PackedStringArray], header: bool) -> void:
	var cells: int = 0
	for row: PackedStringArray in rows:
		cells += table.columns
	while table.get_child_count() < cells:
		var label: Label = Label.new()
		label.add_theme_font_size_override(&"font_size", FONT_SIZE)
		table.add_child(label)
	while table.get_child_count() > cells:
		var extra: Node = table.get_child(table.get_child_count() - 1)
		table.remove_child(extra)
		extra.queue_free()
	var dim: Color = get_theme_color(&"secondary_text", &"UiTokens")
	for r: int in rows.size():
		var row: PackedStringArray = rows[r]
		for c: int in table.columns:
			var label: Label = table.get_child(r * table.columns + c) as Label
			label.text = row[c] if c < row.size() else ""
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if c == 0 or not header else HORIZONTAL_ALIGNMENT_RIGHT
			if (header and r == 0) or (not header and row[0] == ""):
				label.add_theme_color_override(&"font_color", dim)
			else:
				label.remove_theme_color_override(&"font_color")
