class_name NoiseLayer
extends OverlayLayer
## Noise (DESIGN.md "Stream, surges and noise"): the cloud the player's activity sends into the
## land, which makes nests stream harder and wakes dens. A developer layer: the player hears
## about it through the burrows, not a map.
## Violet to magenta to a pale pink: hues no other layer uses, going from dark to light so some
## part of the cloud stands out on any ground, from snow to night.

const FAINT: Color = Color(0.45, 0.15, 1.0, 0.0)
const LOW: Color = Color(0.5, 0.15, 1.0, 0.45)
const MID: Color = Color(0.95, 0.05, 0.65, 0.6)
const LOUD: Color = Color(1.0, 0.65, 0.9, 0.7)

var _noise: NoiseMap
var _full: float = 40.0


## [param full]: noise at which the cloud reaches its loudest color.
func _init(noise: NoiseMap = null, full: float = 40.0) -> void:
	id = &"noise"
	title = "Noise"
	hint = "What the base sends out into the land: nests it reaches stream harder, dens wake."
	dev = true
	_noise = noise
	_full = full
	cell = noise.cell if noise != null else 16.0
	ramp = Gradient.new()
	ramp.set_color(0, FAINT)
	ramp.set_color(1, LOUD)
	ramp.add_point(0.2, LOW)
	ramp.add_point(0.6, MID)
	legend_low = "quiet"
	legend_high = "%d" % roundi(full)


func field() -> Image:
	return _noise.to_image(_full, ramp) if _noise != null else null


func value_at(at: Vector2) -> String:
	if _noise == null:
		return ""
	return "Noise: %.1f (full at %d)" % [_noise.noise_at(at), roundi(_full)]
