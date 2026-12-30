# OverlayPalette

`game/overlays/overlay_palette.gd` · extends `RefCounted`

The map overlays' shared colors (DESIGN.md "Overlays", user 2026-12-29; #71). A layer asks for colors by what they mean and never names one itself: good_to_bad where more is worse (noise, enemy routes, fighting), amount where more isn't bad (firepower, build speed). A preset swaps both everywhere. State is a pattern, not a hue: planned is outlined and striped, dark (broken) is a near-black fill with pale stripes, so red always means bad.

## Properties

- `good_to_bad: Gradient`: More is worse: from fine to bad.
- `amount: Gradient`: More isn't bad: from little to much.

## Constants

- `FAINT_ALPHA: float = 0.3`: How opaque a field's lowest, middle and highest values are: the ground stays visible under all.
- `LINE_FAINT_ALPHA: float = 0.55`: Thin lines cover little ground, so they may be stronger.
- `GOOD_TO_BAD: Array[PackedColorArray]`: Per preset: low, middle and high (their alpha comes from the scheme above). Checked against every biome's ground in a color blindness simulation; Standard's green and red are hard to see for red-green color blind players, which is what Colorblind is for.
- `STRIPE_EVERY: int = 4`: Field pixels from one stripe to the next.
- `SWATCH: int = 12`: Side of a legend swatch, in pixels.

Also: `PRESET_NAMES: PackedStringArray = ["Standard", "Colorblind"]`, `MIDDLE_ALPHA: float = 0.5`, `STRONG_ALPHA: float = 0.65`, `LINE_STRONG_ALPHA: float = 0.85`, `AMOUNT: Array[PackedColorArray]`, `DARK_FILL: Color = Color(0.03, 0.03, 0.04, 0.6)`, `DARK_STRIPE: Color = Color(0.85, 0.85, 0.82, 0.6)`

## Enums

- `Preset { STANDARD, COLORBLIND }`: The sets of colors the player can pick in the settings (kept by number: add new ones at the end).

## Methods

- `static preset(which: int = Preset.STANDARD) -> OverlayPalette`: The colors of *which* (unknown numbers count as Standard).
- `static for_lines(colors: Gradient) -> Gradient`: *colors* made more opaque, for thin lines.
- `static fading_in(colors: Gradient, start: float) -> Gradient`: *colors* fading in from clear at 0 to their first color at *start*, for a cloud without a hard edge.
- `static planned_color(colors: Gradient) -> Color`: The solid color of the planned pattern: the middle of *colors*, as a line.
- `static planned_at(x: int, y: int, edge: bool, color: Color) -> Color`: The planned pattern at a field pixel: *color* on the outline (*edge*) and on thin stripes, clear between them.
- `static dark_at(x: int, y: int) -> Color`: The dark (broken) pattern at a field pixel: near black with pale stripes, leaning the other way from the planned ones.
- `static planned_swatch(colors: Gradient) -> Texture2D`: The planned pattern as a legend swatch.
- `static dark_swatch() -> Texture2D`: The dark pattern as a legend swatch.

## Private methods

`_ramp`, `_gradient`, `_swatch`

## Used by

[BotLayer](BotLayer.md), [BotPlayer](BotPlayer.md), [FightingLayer](FightingLayer.md), [FirepowerLayer](FirepowerLayer.md), [Main](Main.md), [MapOverlays](MapOverlays.md), [NoiseLayer](NoiseLayer.md), [OverlayLayer](OverlayLayer.md), [PowerLayer](PowerLayer.md), [RoutesLayer](RoutesLayer.md), [SettingsWindow](SettingsWindow.md), [UiPreferences](UiPreferences.md)

## Tested by

[test_overlays](test_overlays.md)
