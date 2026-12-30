class_name SettingsWindow
extends Control
## The centered settings window: window mode, resolution, interface size, the core's color
## (a ColorPickerButton: a button showing the color that opens a picker) and the overlay colors. Changes apply at
## once through the Preferences autoload (which saves them). Gameplay keeps running while it is
## open; Hud closes it on Escape.
## Reset progress only asks (a ConfirmationDialog) and announces the answer; Main does it.

## The player confirmed that their progress over all runs should start from zero.
signal progress_reset_confirmed

@onready var panel: PanelContainer = %Panel
@onready var mode_option: OptionButton = %ModeOption
@onready var resolution_option: OptionButton = %ResolutionOption
@onready var ui_scale_option: OptionButton = %UiScaleOption
@onready var core_color_button: ColorPickerButton = %CoreColorButton
@onready var overlay_palette_option: OptionButton = %OverlayPaletteOption
@onready var close_button: Button = %CloseButton
@onready var note_label: Label = %NoteLabel
@onready var reset_button: Button = %ResetProgressButton
@onready var reset_dialog: ConfirmationDialog = %ResetProgressDialog


func _ready() -> void:
	hide()
	for mode_name: String in UiPreferences.WINDOW_MODE_NAMES:
		mode_option.add_item(mode_name)
	for window_size: Vector2i in UiPreferences.RESOLUTIONS:
		resolution_option.add_item(UiPreferences.resolution_name(window_size))
	for ui_scale: float in UiPreferences.UI_SCALES:
		ui_scale_option.add_item("%d%%" % roundi(ui_scale * 100.0))
	mode_option.item_selected.connect(func(_index: int) -> void: _apply())
	resolution_option.item_selected.connect(func(_index: int) -> void: _apply())
	ui_scale_option.item_selected.connect(func(index: int) -> void:
		Preferences.set_ui_scale(UiPreferences.UI_SCALES[index]))
	core_color_button.edit_alpha = false
	# Live while the player drags in the picker, saved once it closes.
	core_color_button.color_changed.connect(func(color: Color) -> void: Preferences.set_core_color(color, false))
	core_color_button.popup_closed.connect(Preferences.save)
	for preset_name: String in OverlayPalette.PRESET_NAMES:
		overlay_palette_option.add_item(preset_name)
	overlay_palette_option.item_selected.connect(func(index: int) -> void:
		Preferences.set_overlay_palette(index as OverlayPalette.Preset))
	close_button.icon = UiIcons.symbol(&"close")
	close_button.text = ""
	close_button.pressed.connect(close)
	reset_button.pressed.connect(_ask_reset)
	reset_dialog.confirmed.connect(progress_reset_confirmed.emit)


func toggle() -> void:
	if visible:
		close()
	else:
		show()
		_refresh()


func close() -> void:
	reset_dialog.hide()
	hide()


func _ask_reset() -> void:
	reset_dialog.popup_centered()
	reset_dialog.get_cancel_button().grab_focus() # A stray Enter must not wipe anything.


func _refresh() -> void:
	mode_option.select(Preferences.window_mode)
	core_color_button.color = Preferences.core_color
	overlay_palette_option.select(Preferences.overlay_palette)
	ui_scale_option.select(maxi(UiPreferences.UI_SCALES.find(Preferences.ui_scale), 0))
	var screen: Vector2i = DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen()).size
	for i: int in UiPreferences.RESOLUTIONS.size():
		var too_big: bool = not UiPreferences.fits(UiPreferences.RESOLUTIONS[i], screen)
		resolution_option.set_item_disabled(i, too_big)
		resolution_option.set_item_tooltip(i, "Bigger than this screen's free area" if too_big else "")
	resolution_option.select(maxi(UiPreferences.RESOLUTIONS.find(Preferences.resolution), 0))
	var windowed: bool = Preferences.window_mode == UiPreferences.WindowMode.WINDOWED
	resolution_option.disabled = not windowed
	note_label.text = "Window size. Fullscreen uses the screen's own resolution." if windowed \
		else "Fullscreen uses the screen's own resolution."
	if not Preferences.can_change_window():
		note_label.text = "The game runs inside the editor: run it on its own to change the window."


func _apply() -> void:
	Preferences.set_display(mode_option.selected as UiPreferences.WindowMode,
		UiPreferences.RESOLUTIONS[resolution_option.selected])
	_refresh()
