class_name NoiseLayer
extends OverlayLayer
## Noise (DESIGN.md "Stream, surges and noise"): the cloud the player's activity sends into the
## land, which makes nests stream harder and wakes dens. A developer layer: the player hears
## about it through the burrows, not a map.

## Where along the ramp the cloud's first full color sits; below it the cloud fades out.
const FADE_IN: float = 0.2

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
	use_palette(OverlayPalette.preset())
	legend_low = "quiet"
	legend_high = "%d" % roundi(full)


func use_palette(palette: OverlayPalette) -> void:
	ramp = OverlayPalette.fading_in(palette.good_to_bad, FADE_IN)


func field() -> Image:
	return _noise.to_image(_full, ramp) if _noise != null else null


func value_at(at: Vector2) -> String:
	if _noise == null:
		return ""
	return "Noise: %.1f (full at %d)" % [_noise.noise_at(at), roundi(_full)]
