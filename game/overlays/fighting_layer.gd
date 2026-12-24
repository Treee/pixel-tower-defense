class_name FightingLayer
extends OverlayLayer
## Fighting heat (DESIGN.md "Overlays"): where the fighting is and was, from the activity map
## the bot picks its fronts from: the damage enemies take, where they stand when hit, fading by
## half every half-life. Colored by the square root of the share of the
## hottest cell, so a small fight still shows beside the main front.

## Cells below this share of the hottest stay clear.
const MIN_SHARE: float = 0.01
const COOL: Color = Color(1.0, 0.8, 0.35, 0.12)
const HOT: Color = Color(0.85, 0.05, 0.05, 0.75)

var _activity: ActivityMap
## The last values read and their hottest cell, for the tooltip.
var _heat: PackedFloat32Array = PackedFloat32Array()
var _hottest: float = 0.0


func _init(activity: ActivityMap = null) -> void:
	id = &"fighting"
	title = "Fighting heat"
	_activity = activity
	cell = activity.cell if activity != null else 16.0
	var half: String = "%d s" % roundi(activity.half_life) if activity != null else "a while"
	hint = "Where enemies took damage, where they stood; it fades by half in %s." % half
	ramp = Gradient.new()
	ramp.set_color(0, COOL)
	ramp.set_color(1, HOT)
	legend_low = "a little"
	legend_high = "hottest"


func field() -> Image:
	if _activity == null:
		return null
	_heat = _activity.values()
	_hottest = _activity.max_heat()
	legend_high = "hottest (%s)" % _amount(_hottest)
	return to_image(_heat, _activity.size(), _hottest)


func value_at(at: Vector2) -> String:
	if _activity == null or _heat.is_empty():
		return ""
	var index: int = OverlayLayer.cell_index(at, cell, _activity.size())
	if index < 0 or index >= _heat.size():
		return ""
	return heat_text(_heat[index], _hottest)


## The tooltip line for a cell holding [param heat] when the hottest holds [param hottest].
static func heat_text(heat: float, hottest: float) -> String:
	if heat <= 0.0 or hottest <= 0.0 or heat < hottest * MIN_SHARE:
		return "Fighting: quiet"
	return "Fighting heat: %s (%d%% of the hottest)" % [_amount(heat), roundi(heat / hottest * 100.0)]


static func _amount(value: float) -> String:
	return "%d" % roundi(value) if value >= 10.0 else "%.1f" % value


## Heat per cell ([param size]² cells) as a picture: clear below MIN_SHARE of [param hottest],
## else from COOL to HOT by the square root of the share.
static func to_image(heat: PackedFloat32Array, size: int, hottest: float) -> Image:
	var image: Image = Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	if hottest <= 0.0:
		return image
	for index: int in heat.size():
		var share: float = heat[index] / hottest
		if share < MIN_SHARE:
			continue
		image.set_pixel(index % size, floori(index / float(size)), COOL.lerp(HOT, sqrt(minf(share, 1.0))))
	return image
