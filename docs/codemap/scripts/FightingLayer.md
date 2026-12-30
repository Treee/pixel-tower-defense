# FightingLayer

`game/overlays/fighting_layer.gd` · extends [OverlayLayer](OverlayLayer.md)

Fighting heat (DESIGN.md "Overlays"): where the fighting is and was, from the activity map the bot picks its fronts from: the damage enemies take, where they stand when hit, fading by half every half-life. Colored by the square root of the share of the hottest cell, so a small fight still shows beside the main front.

## Constants

- `MIN_SHARE: float = 0.01`: Cells below this share of the hottest stay clear.

## Methods

- `_init(activity: ActivityMap = null) -> void`
- `use_palette(palette: OverlayPalette) -> void`
- `field() -> Image`
- `value_at(at: Vector2) -> String`
- `static heat_text(heat: float, hottest: float) -> String`: The tooltip line for a cell holding *heat* when the hottest holds *hottest*.
- `static to_image(heat: PackedFloat32Array, size: int, hottest: float, colors: Gradient) -> Image`: Heat per cell (*size*² cells) as a picture: clear below MIN_SHARE of *hottest*, else along *colors* by the square root of the share.

## Private methods

`_amount`

## Uses

[ActivityMap](ActivityMap.md), [OverlayLayer](OverlayLayer.md), [OverlayPalette](OverlayPalette.md)

## Used by

[Main](Main.md)

## Tested by

[test_overlay_scenarios](test_overlay_scenarios.md), [test_overlays](test_overlays.md)
