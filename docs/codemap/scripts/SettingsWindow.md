# SettingsWindow

`game/ui/settings_window.gd` · extends `Control`

The centered settings window: window mode, resolution, interface size, the core's color (a ColorPickerButton: a button showing the color that opens a picker) and the overlay colors. Changes apply at once through the Preferences autoload (which saves them). Gameplay keeps running while it is open; Hud closes it on Escape. Reset progress only asks (a ConfirmationDialog) and announces the answer; Main does it.

## Signals

- `progress_reset_confirmed`: The player confirmed that their progress over all runs should start from zero.

## Properties

- `@onready panel: PanelContainer = %Panel`
- `@onready mode_option: OptionButton = %ModeOption`
- `@onready resolution_option: OptionButton = %ResolutionOption`
- `@onready ui_scale_option: OptionButton = %UiScaleOption`
- `@onready core_color_button: ColorPickerButton = %CoreColorButton`
- `@onready overlay_palette_option: OptionButton = %OverlayPaletteOption`
- `@onready close_button: Button = %CloseButton`
- `@onready note_label: Label = %NoteLabel`
- `@onready reset_button: Button = %ResetProgressButton`
- `@onready reset_dialog: ConfirmationDialog = %ResetProgressDialog`

## Methods

- `toggle() -> void`
- `close() -> void`

## Private methods

`_ready`, `_ask_reset`, `_refresh`, `_apply`

## In scenes and resources

- `game/ui/settings_window.tscn` node `.` (Control)

## Uses

[OverlayPalette](OverlayPalette.md), [UiIcons](UiIcons.md), [UiPreferences](UiPreferences.md)

## Used by

[Hud](Hud.md)

## Tested by

[test_lifetime_progress](test_lifetime_progress.md)
