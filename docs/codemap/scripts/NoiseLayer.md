# NoiseLayer

`game/overlays/noise_layer.gd` · extends [OverlayLayer](OverlayLayer.md)

Noise (DESIGN.md "Stream, surges and noise"): the cloud the player's activity sends into the land, which makes nests stream harder and wakes dens. A developer layer: the player hears about it through the burrows, not a map.

## Constants

- `FADE_IN: float = 0.2`: Where along the ramp the cloud's first full color sits; below it the cloud fades out.

## Methods

- `_init(noise: NoiseMap = null, full: float = 40.0) -> void`: *full*: noise at which the cloud reaches its loudest color.
- `use_palette(palette: OverlayPalette) -> void`
- `field() -> Image`
- `value_at(at: Vector2) -> String`

## Uses

[NoiseMap](NoiseMap.md), [OverlayLayer](OverlayLayer.md), [OverlayPalette](OverlayPalette.md)

## Used by

[Main](Main.md)

## Tested by

[test_noise](test_noise.md), [test_overlays](test_overlays.md)
