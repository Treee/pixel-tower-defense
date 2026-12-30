# SettingsWindow

`game/ui/settings_window.gd` · extends `Control`

The centered settings window: window mode, resolution, interface size, the core's color (a ColorPickerButton: a button showing the color that opens a picker) and the overlay colors. Changes apply at once through the Preferences autoload (which saves them). Gameplay keeps running while it is open; Hud closes it on Escape.

## Properties

- `@onready panel: PanelContainer = %Panel`
- `@onready mode_option: OptionButton = %ModeOption`
- `@onready resolution_option: OptionButton = %ResolutionOption`
- `@onready ui_scale_option: OptionButton = %UiScaleOption`
- `@onready core_color_button: ColorPickerButton = %CoreColorButton`
- `@onready overlay_palette_option: OptionButton = %OverlayPaletteOption`
- `@onready close_button: Button = %CloseButton`
- `@onready note_label: Label = %NoteLabel`

## Methods

- `toggle() -> void`
- `close() -> void`

## Private methods

`_ready`, `_refresh`, `_apply`

## In scenes and resources

- `game/ui/settings_window.tscn` node `.` (Control)

## Uses

[OverlayPalette](OverlayPalette.md), [UiIcons](UiIcons.md), [UiPreferences](UiPreferences.md)

## Used by

[Hud](Hud.md)
