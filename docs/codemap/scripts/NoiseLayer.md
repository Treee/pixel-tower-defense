# NoiseLayer

`game/overlays/noise_layer.gd` · extends [OverlayLayer](OverlayLayer.md)

Noise (DESIGN.md "Stream, surges and noise"): the cloud the player's activity sends into the land, which makes nests stream harder and wakes dens. A developer layer: the player hears about it through the burrows, not a map. Violet to magenta to a pale pink: hues no other layer uses, going from dark to light so some part of the cloud stands out on any ground, from snow to night.

## Constants

`FAINT: Color = Color(0.45, 0.15, 1.0, 0.0)`, `LOW: Color = Color(0.5, 0.15, 1.0, 0.45)`, `MID: Color = Color(0.95, 0.05, 0.65, 0.6)`, `LOUD: Color = Color(1.0, 0.65, 0.9, 0.7)`

## Methods

- `_init(noise: NoiseMap = null, full: float = 40.0) -> void`: *full*: noise at which the cloud reaches its loudest color.
- `field() -> Image`
- `value_at(at: Vector2) -> String`

## Uses

[NoiseMap](NoiseMap.md), [OverlayLayer](OverlayLayer.md)

## Used by

[Main](Main.md)

## Tested by

[test_noise](test_noise.md), [test_overlays](test_overlays.md)
