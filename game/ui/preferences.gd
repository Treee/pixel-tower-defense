class_name UiPreferences
extends Node
## The player's own settings, kept between runs and apart from run state (autoload
## `Preferences`): the window (mode and resolution), the interface size and which resources the
## HUD shows (pins, by resource name so they survive id changes). Saved as a ConfigFile in
## user://. Anything missing or unknown in the file falls back to the default, so a file from an
## older or newer build never breaks the game. Also the core's color (user, 2026-12-21: the player
## picks it) and the map overlay (which one, its colors, and whether tools bring theirs).

## The display changed (the window was resized or switched mode).
signal display_changed
## The interface size or the HUD's pins changed.
signal hud_changed
## The player picked a new core color.
signal core_color_changed(color: Color)
## The player picked other overlay colors ([enum OverlayPalette.Preset]).
signal overlay_palette_changed(preset: int)

enum WindowMode { WINDOWED, FULLSCREEN }
const WINDOW_MODE_NAMES: PackedStringArray = ["Windowed", "Fullscreen"]

## Common 16:9 window sizes, smallest first (HD, laptop HD, HD+, Full HD, QHD, 4K).
const RESOLUTIONS: Array[Vector2i] = [
	Vector2i(1280, 720), Vector2i(1366, 768), Vector2i(1600, 900),
	Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3840, 2160),
]
const DEFAULT_RESOLUTION: Vector2i = Vector2i(1280, 720)
const PATH: String = "user://preferences.cfg"
const DISPLAY: String = "display"
const HUD: String = "hud"
## Interface sizes offered, as a share of the normal size.
const UI_SCALES: Array[float] = [0.75, 0.9, 1.0, 1.1, 1.25, 1.5]
## Resources the HUD shows until the player picks (by name).
const DEFAULT_PINS: PackedStringArray = ["Rubble", "Ore", "Power", "Essence"]
## The core's color until the player picks one: the cyan it always had.
const DEFAULT_CORE_COLOR: Color = Color(0.3, 0.9, 1.0)

var window_mode: WindowMode = WindowMode.WINDOWED
var resolution: Vector2i = DEFAULT_RESOLUTION
var ui_scale: float = 1.0
var pins: PackedStringArray = DEFAULT_PINS.duplicate()
## The quickbar's tools by name, a PackedStringArray per row (see QuickbarLayout); empty: the
## default layout.
var quickbar: Array = []
## The core's color (opaque).
var core_color: Color = DEFAULT_CORE_COLOR
## The map overlay picked by hand (OverlayLayer.id; "" for none).
var overlay: String = ""
## The overlays' colors.
var overlay_palette: OverlayPalette.Preset = OverlayPalette.Preset.STANDARD
## Picking a tool shows the overlay it brings (a turret: Firepower) while it is picked.
var overlay_follows_tool: bool = true
var _path: String = PATH


func _ready() -> void:
	load_from(PATH)
	apply_display()


## Reads [param path]; values it lacks keep their defaults.
func load_from(path: String) -> void:
	_path = path
	var file: ConfigFile = ConfigFile.new()
	if file.load(path) != OK:
		return
	var mode: int = file.get_value(DISPLAY, "window_mode", WindowMode.WINDOWED)
	window_mode = mode as WindowMode if mode >= 0 and mode < WINDOW_MODE_NAMES.size() else WindowMode.WINDOWED
	var size: Variant = file.get_value(DISPLAY, "resolution", DEFAULT_RESOLUTION)
	resolution = size if size is Vector2i and RESOLUTIONS.has(size) else DEFAULT_RESOLUTION
	var scale: Variant = file.get_value(HUD, "ui_scale", 1.0)
	ui_scale = scale if scale is float and UI_SCALES.has(scale) else 1.0
	var pinned: Variant = file.get_value(HUD, "pins", DEFAULT_PINS)
	pins = pinned if pinned is PackedStringArray else DEFAULT_PINS.duplicate()
	var bar: Variant = file.get_value(HUD, "quickbar", [])
	quickbar = bar if bar is Array else []
	var core: Variant = file.get_value(DISPLAY, "core_color", DEFAULT_CORE_COLOR)
	core_color = opaque(core) if core is Color else DEFAULT_CORE_COLOR
	var shown: Variant = file.get_value(HUD, "overlay", "")
	overlay = shown if shown is String else ""
	var follows: Variant = file.get_value(HUD, "overlay_follows_tool", true)
	overlay_follows_tool = follows if follows is bool else true
	var colors: Variant = file.get_value(HUD, "overlay_palette", OverlayPalette.Preset.STANDARD)
	overlay_palette = colors as OverlayPalette.Preset \
		if colors is int and colors >= 0 and colors < OverlayPalette.PRESET_NAMES.size() \
		else OverlayPalette.Preset.STANDARD


## Writes the settings to the file they were loaded from.
func save() -> void:
	var file: ConfigFile = ConfigFile.new()
	file.load(_path) # Keeps sections other builds wrote.
	file.set_value(DISPLAY, "window_mode", window_mode)
	file.set_value(DISPLAY, "resolution", resolution)
	file.set_value(HUD, "ui_scale", ui_scale)
	file.set_value(HUD, "pins", pins)
	file.set_value(HUD, "quickbar", quickbar)
	file.set_value(DISPLAY, "core_color", core_color)
	file.set_value(HUD, "overlay", overlay)
	file.set_value(HUD, "overlay_follows_tool", overlay_follows_tool)
	file.set_value(HUD, "overlay_palette", overlay_palette)
	file.save(_path)


## Sets the window mode and resolution, saves and applies them.
func set_display(mode: WindowMode, size: Vector2i) -> void:
	window_mode = mode
	resolution = size if RESOLUTIONS.has(size) else DEFAULT_RESOLUTION
	save()
	apply_display()


## Sets the interface size (one of UI_SCALES) and saves it.
func set_ui_scale(scale: float) -> void:
	ui_scale = scale if UI_SCALES.has(scale) else 1.0
	save()
	hud_changed.emit()


## The pinned resources that exist in this build, as ResourceCatalog ids (unknown names are
## kept in the file but skipped here).
func pinned_ids() -> Array[int]:
	var ids: Array[int] = []
	for resource: int in UiContent.resource_ids():
		if pins.has(UiContent.resource_name(resource)):
			ids.append(resource)
	return ids


## Pins or unpins [param resource] (a ResourceCatalog id) and saves.
func set_pinned(resource: int, on: bool) -> void:
	var resource_name: String = UiContent.resource_name(resource)
	if on and not pins.has(resource_name):
		pins.append(resource_name)
	elif not on and pins.has(resource_name):
		pins.remove_at(pins.find(resource_name))
	save()
	hud_changed.emit()


## Sets the core's color (made opaque) and tells whoever shows the core; saves it unless
## [param keep] is false (while the player drags in the picker: [method save] when it closes).
func set_core_color(color: Color, keep: bool = true) -> void:
	core_color = opaque(color)
	if keep:
		save()
	core_color_changed.emit(core_color)


## [param color] with full alpha: the core is never see-through.
static func opaque(color: Color) -> Color:
	return Color(color.r, color.g, color.b, 1.0)


## Keeps the quickbar's layout ([method QuickbarLayout.to_names]) and saves.
func set_quickbar(names: Array) -> void:
	quickbar = names.duplicate(true)
	save()


## Keeps the map overlay picked by hand (an OverlayLayer.id, "" for none) and saves.
func set_overlay(id: String) -> void:
	overlay = id
	save()


## Whether picking a tool shows the overlay it brings; saves.
func set_overlay_follows_tool(on: bool) -> void:
	overlay_follows_tool = on
	save()


## Sets the overlays' colors, saves and tells whoever shows them.
func set_overlay_palette(preset: OverlayPalette.Preset) -> void:
	overlay_palette = preset
	save()
	overlay_palette_changed.emit(overlay_palette)


## Puts the window in the chosen mode; a window gets the chosen size, made to fit the screen's
## usable area, and is centered. Does nothing without a real display (headless tests) or when
## the game runs embedded in the editor (the editor owns that window).
func apply_display() -> void:
	if not can_change_window():
		return
	if window_mode == WindowMode.FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		var usable: Rect2i = DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
		var size: Vector2i = fit(resolution, usable.size)
		DisplayServer.window_set_size(size)
		DisplayServer.window_set_position(usable.position + Vector2i(Vector2(usable.size - size) * 0.5))
	display_changed.emit()


## False without a real display (headless tests) and while the game runs inside the editor's
## Game tab, where the editor sizes the window.
func can_change_window() -> bool:
	return DisplayServer.get_name() != "headless" and not Engine.is_embedded_in_editor() \
		and not get_window().is_embedded()


## Whether [param size] fits on a screen whose usable area is [param screen].
static func fits(size: Vector2i, screen: Vector2i) -> bool:
	return size.x <= screen.x and size.y <= screen.y


## [param size] if it fits [param screen], else the largest listed resolution that does (the
## smallest listed one if none fits).
static func fit(size: Vector2i, screen: Vector2i) -> Vector2i:
	if fits(size, screen):
		return size
	var best: Vector2i = RESOLUTIONS[0]
	for candidate: Vector2i in RESOLUTIONS:
		if fits(candidate, screen):
			best = candidate
	return best


## "1920 × 1080" for a menu.
static func resolution_name(size: Vector2i) -> String:
	return "%d × %d" % [size.x, size.y]
