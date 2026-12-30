class_name OverlayPalette
extends RefCounted
## The map overlays' shared colors (DESIGN.md "Overlays", user 2026-12-29; #71). A layer asks for
## colors by what they mean and never names one itself: good_to_bad where more is worse (noise,
## enemy routes, fighting), amount where more isn't bad (firepower, build speed). A preset swaps
## both everywhere. State is a pattern, not a hue: planned is outlined and striped, dark (broken)
## is a near-black fill with pale stripes, so red always means bad.

## The sets of colors the player can pick in the settings (kept by number: add new ones at the end).
enum Preset { STANDARD, COLORBLIND }
const PRESET_NAMES: PackedStringArray = ["Standard", "Colorblind"]

## How opaque a field's lowest, middle and highest values are: the ground stays visible under all.
const FAINT_ALPHA: float = 0.3
const MIDDLE_ALPHA: float = 0.5
const STRONG_ALPHA: float = 0.65
## Thin lines cover little ground, so they may be stronger.
const LINE_FAINT_ALPHA: float = 0.55
const LINE_STRONG_ALPHA: float = 0.85

## Per preset: low, middle and high (their alpha comes from the scheme above). Checked against
## every biome's ground in a color blindness simulation; Standard's green and red are hard to see
## for red-green color blind players, which is what Colorblind is for.
const GOOD_TO_BAD: Array[PackedColorArray] = [
	[Color(0.1, 0.75, 0.5), Color(1.0, 0.85, 0.2), Color(1.0, 0.15, 0.1)],
	[Color(0.15, 0.4, 1.0), Color(1.0, 0.93, 0.6), Color(1.0, 0.38, 0.0)],
]
const AMOUNT: Array[PackedColorArray] = [
	[Color(0.1, 0.25, 0.85), Color(0.15, 0.75, 1.0), Color(0.92, 0.98, 1.0)],
	[Color(0.38, 0.1, 0.78), Color(0.72, 0.5, 0.95), Color(0.97, 0.92, 1.0)],
]

const DARK_FILL: Color = Color(0.03, 0.03, 0.04, 0.6)
const DARK_STRIPE: Color = Color(0.85, 0.85, 0.82, 0.6)
## Field pixels from one stripe to the next.
const STRIPE_EVERY: int = 4
## Side of a legend swatch, in pixels.
const SWATCH: int = 12

## More is worse: from fine to bad.
var good_to_bad: Gradient
## More isn't bad: from little to much.
var amount: Gradient


## The colors of [param which] (unknown numbers count as Standard).
static func preset(which: int = Preset.STANDARD) -> OverlayPalette:
	var index: int = which if which >= 0 and which < PRESET_NAMES.size() else int(Preset.STANDARD)
	var palette: OverlayPalette = OverlayPalette.new()
	palette.good_to_bad = _ramp(GOOD_TO_BAD[index])
	palette.amount = _ramp(AMOUNT[index])
	return palette


static func _ramp(colors: PackedColorArray) -> Gradient:
	return _gradient([0.0, 0.5, 1.0], [Color(colors[0], FAINT_ALPHA), Color(colors[1], MIDDLE_ALPHA),
		Color(colors[2], STRONG_ALPHA)])


static func _gradient(offsets: PackedFloat32Array, colors: PackedColorArray) -> Gradient:
	var gradient: Gradient = Gradient.new()
	gradient.offsets = offsets
	gradient.colors = colors
	return gradient


## [param colors] made more opaque, for thin lines.
static func for_lines(colors: Gradient) -> Gradient:
	var stronger: PackedColorArray = colors.colors
	for i: int in stronger.size():
		stronger[i].a = remap(stronger[i].a, FAINT_ALPHA, STRONG_ALPHA, LINE_FAINT_ALPHA, LINE_STRONG_ALPHA)
	return _gradient(colors.offsets, stronger)


## [param colors] fading in from clear at 0 to their first color at [param start], for a cloud
## without a hard edge.
static func fading_in(colors: Gradient, start: float) -> Gradient:
	var offsets: PackedFloat32Array = [0.0]
	var faded: PackedColorArray = [Color(colors.colors[0], 0.0)]
	for i: int in colors.offsets.size():
		offsets.append(lerpf(start, 1.0, colors.offsets[i]))
		faded.append(colors.colors[i])
	return _gradient(offsets, faded)


## The solid color of the planned pattern: the middle of [param colors], as a line.
static func planned_color(colors: Gradient) -> Color:
	return Color(colors.sample(0.5), LINE_FAINT_ALPHA)


## The planned pattern at a field pixel: [param color] on the outline ([param edge]) and on
## thin stripes, clear between them.
static func planned_at(x: int, y: int, edge: bool, color: Color) -> Color:
	return color if edge or (x + y) % STRIPE_EVERY == 0 else Color(color, 0.0)


## The dark (broken) pattern at a field pixel: near black with pale stripes, leaning the other way
## from the planned ones.
static func dark_at(x: int, y: int) -> Color:
	return DARK_STRIPE if posmod(x - y, STRIPE_EVERY) == 0 else DARK_FILL


## The planned pattern as a legend swatch.
static func planned_swatch(colors: Gradient) -> Texture2D:
	var color: Color = planned_color(colors)
	return _swatch(func(x: int, y: int) -> Color:
		return planned_at(x, y, x == 0 or y == 0 or x == SWATCH - 1 or y == SWATCH - 1, color))


## The dark pattern as a legend swatch.
static func dark_swatch() -> Texture2D:
	return _swatch(dark_at)


static func _swatch(color_at: Callable) -> Texture2D:
	var image: Image = Image.create_empty(SWATCH, SWATCH, false, Image.FORMAT_RGBA8)
	for y: int in SWATCH:
		for x: int in SWATCH:
			image.set_pixel(x, y, color_at.call(x, y))
	return ImageTexture.create_from_image(image)
