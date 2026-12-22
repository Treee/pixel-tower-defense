class_name CoreResources
extends PanelContainer
## The top-left module: core integrity, then one gauge per resource (built from the content
## list, so new resources show up without scene edits). Hovering a row gives its details.

## Core bar colors: amber below this share of max HP, red below LOW_CORE.
const HURT_CORE: float = 0.5
const LOW_CORE: float = 0.25
const GAUGE_SCENE: PackedScene = preload("res://game/ui/hud/resource_gauge.tscn")
## Rate changes smaller than this (per second, each second) count as steady in the tooltip.
const TREND_SHOWN: float = 0.1

var _gauges: Dictionary[int, ResourceGauge] = {}
var _core_fill: StyleBoxFlat

@onready var core_icon: TextureRect = %CoreIcon
@onready var core_bar: ProgressBar = %CoreBar
@onready var core_label: Label = %CoreLabel
@onready var resource_rows: VBoxContainer = %ResourceRows


func _ready() -> void:
	_show_core_color(Preferences.core_color)
	Preferences.core_color_changed.connect(_show_core_color)
	_core_fill = (get_theme_stylebox(&"fill", &"ProgressBar") as StyleBoxFlat).duplicate()
	core_bar.add_theme_stylebox_override(&"fill", _core_fill)
	for resource: int in UiContent.resource_ids():
		var gauge: ResourceGauge = GAUGE_SCENE.instantiate()
		resource_rows.add_child(gauge)
		gauge.setup(resource)
		_gauges[resource] = gauge
		show_resource(resource, 0, 0, {}, 0.0, 0.0, PackedStringArray())


func set_core_hp(hp: int, max_hp: int) -> void:
	core_bar.max_value = max_hp
	core_bar.value = hp
	core_label.text = str(hp)
	var share: float = hp / float(maxi(max_hp, 1))
	var token: StringName = &"text"
	if share < LOW_CORE:
		token = &"danger"
	elif share < HURT_CORE:
		token = &"warning"
	_core_fill.bg_color = get_theme_color(token, &"UiTokens")
	tooltip_text = "Core %d / %d\nIf it falls, the run is lost." % [hp, max_hp]


func _show_core_color(color: Color) -> void:
	core_icon.texture = UiIcons.symbol(&"core", 2, color.lightened(0.15))


## Shows only the [param pinned] resources (ResourceCatalog ids).
func set_pinned(pinned: Array[int]) -> void:
	for resource: int in _gauges:
		_gauges[resource].visible = pinned.has(resource)


## Shows one resource: amount and gauge, and the details in its tooltip (tooltip_for).
func show_resource(resource: int, amount: int, cap: int, sources: Dictionary, net: float, trend: float,
		limits: PackedStringArray) -> void:
	if not _gauges.has(resource):
		return
	_gauges[resource].show_amount(amount, cap, is_losing(sources))
	_gauges[resource].tooltip_text = tooltip_for(resource, amount, cap, sources, net, trend, limits)


## Whether income is being lost at the cap now ([param sources]: name -> rate per second).
static func is_losing(sources: Dictionary) -> bool:
	return sources.get(RunState.LOST, 0.0) < -0.05


## A resource's details: amount / cap and its state, each source and use ([param sources]:
## name -> rate per second, negative for uses), the net rate (velocity), whether it is rising
## or falling (acceleration) and the [param limits].
static func tooltip_for(resource: int, amount: int, cap: int, sources: Dictionary, net: float, trend: float,
		limits: PackedStringArray) -> String:
	var losing: bool = is_losing(sources)
	var resource_name: String = UiContent.resource_name(resource)
	var lines: PackedStringArray = []
	if UiContent.is_capped(resource):
		lines.append("%s %d / %d" % [resource_name, amount, cap])
		if losing:
			lines.append("Store full: income is being lost")
		elif UiContent.warns_when_full(resource) and amount >= cap * UiContent.NEAR_FULL:
			lines.append("Nearly full")
	else:
		lines.append("%s %d" % [resource_name, amount])
	var names: Array = sources.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return sources[a] > sources[b])
	for source: String in names:
		if absf(sources[source]) >= 0.05:
			lines.append("  %s/s  %s" % [signed(sources[source]), source])
	var change: String = "steady"
	if absf(trend) > TREND_SHOWN:
		change = "%s %s/s each second" % ["rising" if trend > 0.0 else "falling", String.num(absf(trend), 1)]
	lines.append("Net %s/s, %s" % [signed(net), change])
	for limit: String in limits:
		lines.append(limit)
	return "\n".join(lines)


## A rate with its sign: "+1.5", "-0.3".
static func signed(value: float) -> String:
	return ("-" if value < -0.05 else "+") + String.num(absf(value), 1)
