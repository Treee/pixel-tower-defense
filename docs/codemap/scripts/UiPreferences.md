# UiPreferences

`game/ui/preferences.gd` · extends `Node` · autoload `Preferences`

The player's own settings, kept between runs and apart from run state (autoload `Preferences`): the window (mode and resolution), the interface size and which resources the HUD shows (pins, by resource name so they survive id changes). Saved as a ConfigFile in user://. Anything missing or unknown in the file falls back to the default, so a file from an older or newer build never breaks the game. Also the core's color (user, 2026-12-21: the player picks it) and the map overlay (which one, its colors, and whether tools bring theirs).

## Signals

- `display_changed`: The display changed (the window was resized or switched mode).
- `hud_changed`: The interface size or the HUD's pins changed.
- `core_color_changed(color: Color)`: The player picked a new core color.
- `overlay_palette_changed(preset: int)`: The player picked other overlay colors (`OverlayPalette.Preset`).

## Properties

- `window_mode: WindowMode = WindowMode.WINDOWED`
- `resolution: Vector2i = DEFAULT_RESOLUTION`
- `ui_scale: float = 1.0`
- `pins: PackedStringArray = DEFAULT_PINS.duplicate()`
- `quickbar: Array = []`: The quickbar's tools by name, a PackedStringArray per row (see QuickbarLayout); empty: the default layout.
- `core_color: Color = DEFAULT_CORE_COLOR`: The core's color (opaque).
- `overlay: String = ""`: The map overlay picked by hand (OverlayLayer.id; "" for none).
- `overlay_palette: OverlayPalette.Preset = OverlayPalette.Preset.STANDARD`: The overlays' colors.
- `overlay_follows_tool: bool = true`: Picking a tool shows the overlay it brings (a turret: Firepower) while it is picked.

## Constants

- `RESOLUTIONS: Array[Vector2i]`: Common 16:9 window sizes, smallest first (HD, laptop HD, HD+, Full HD, QHD, 4K).
- `UI_SCALES: Array[float] = [0.75, 0.9, 1.0, 1.1, 1.25, 1.5]`: Interface sizes offered, as a share of the normal size.
- `DEFAULT_PINS: PackedStringArray = ["Rubble", "Ore", "Power", "Essence"]`: Resources the HUD shows until the player picks (by name).
- `DEFAULT_CORE_COLOR: Color = Color(0.3, 0.9, 1.0)`: The core's color until the player picks one: the cyan it always had.

Also: `WINDOW_MODE_NAMES: PackedStringArray = ["Windowed", "Fullscreen"]`, `DEFAULT_RESOLUTION: Vector2i = Vector2i(1280, 720)`, `PATH: String = "user://preferences.cfg"`, `DISPLAY: String = "display"`, `HUD: String = "hud"`

## Enums

- `WindowMode { WINDOWED, FULLSCREEN }`

## Methods

- `load_from(path: String) -> void`: Reads *path*; values it lacks keep their defaults.
- `save() -> void`: Writes the settings to the file they were loaded from.
- `set_display(mode: WindowMode, size: Vector2i) -> void`: Sets the window mode and resolution, saves and applies them.
- `set_ui_scale(scale: float) -> void`: Sets the interface size (one of UI_SCALES) and saves it.
- `pinned_ids() -> Array[int]`: The pinned resources that exist in this build, as ResourceCatalog ids (unknown names are kept in the file but skipped here).
- `set_pinned(resource: int, on: bool) -> void`: Pins or unpins *resource* (a ResourceCatalog id) and saves.
- `set_core_color(color: Color, keep: bool = true) -> void`: Sets the core's color (made opaque) and tells whoever shows the core; saves it unless *keep* is false (while the player drags in the picker: `save()` when it closes).
- `static opaque(color: Color) -> Color`: *color* with full alpha: the core is never see-through.
- `set_quickbar(names: Array) -> void`: Keeps the quickbar's layout (`QuickbarLayout.to_names()`) and saves.
- `set_overlay(id: String) -> void`: Keeps the map overlay picked by hand (an OverlayLayer.id, "" for none) and saves.
- `set_overlay_follows_tool(on: bool) -> void`: Whether picking a tool shows the overlay it brings; saves.
- `set_overlay_palette(preset: OverlayPalette.Preset) -> void`: Sets the overlays' colors, saves and tells whoever shows them.
- `apply_display() -> void`: Puts the window in the chosen mode; a window gets the chosen size, made to fit the screen's usable area, and is centered. Does nothing without a real display (headless tests) or when the game runs embedded in the editor (the editor owns that window).
- `can_change_window() -> bool`: False without a real display (headless tests) and while the game runs inside the editor's Game tab, where the editor sizes the window.
- `static fits(size: Vector2i, screen: Vector2i) -> bool`: Whether *size* fits on a screen whose usable area is *screen*.
- `static fit(size: Vector2i, screen: Vector2i) -> Vector2i`: *size* if it fits *screen*, else the largest listed resolution that does (the smallest listed one if none fits).
- `static resolution_name(size: Vector2i) -> String`: "1920 × 1080" for a menu.

## Private methods

`_ready`

## Uses

[OverlayPalette](OverlayPalette.md), [UiContent](UiContent.md)

## Used by

[CoreResources](CoreResources.md), [Hud](Hud.md), [Main](Main.md), [SettingsWindow](SettingsWindow.md), [unit_scale](unit_scale.md)

## Tested by

[test_management](test_management.md), [test_overlays](test_overlays.md), [test_ui_foundation](test_ui_foundation.md)
