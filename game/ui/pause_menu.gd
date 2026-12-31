class_name PauseMenu
extends Control
## The Esc menu: Resume, Settings, Restart run and Quit game over a dimmed game. It only shows
## itself and announces what was picked; Main pauses the game while it is open and does the rest.
## While open it keeps mouse and keys from the game: the dimmed background takes the mouse, and
## keys the menu itself doesn't use stop here.

## The menu opened or closed.
signal toggled(open: bool)
## The player wants the settings window (over this menu).
signal settings_pressed
## The player confirmed starting a new run.
signal restart_confirmed
## The player confirmed quitting the game.
signal quit_confirmed

@onready var center: Control = %Center
@onready var resume_button: Button = %ResumeButton
@onready var settings_button: Button = %SettingsButton
@onready var restart_button: Button = %RestartButton
@onready var quit_button: Button = %QuitButton
@onready var restart_dialog: ConfirmationDialog = %RestartDialog
@onready var quit_dialog: ConfirmationDialog = %QuitDialog


func _ready() -> void:
	hide()
	resume_button.pressed.connect(close)
	settings_button.pressed.connect(settings_pressed.emit)
	restart_button.pressed.connect(_ask.bind(restart_dialog))
	quit_button.pressed.connect(_ask.bind(quit_dialog))
	restart_dialog.confirmed.connect(restart_confirmed.emit)
	quit_dialog.confirmed.connect(quit_confirmed.emit)


# Runs after the buttons had their turn and before any _unhandled_input, so arrows and Enter
# work in the menu while the game's own keys (speed, tools, windows) do nothing.
func _unhandled_key_input(_event: InputEvent) -> void:
	if visible:
		get_viewport().set_input_as_handled()


func open() -> void:
	if visible:
		return
	show()
	show_buttons(true)
	toggled.emit(true)


func close() -> void:
	if not visible:
		return
	restart_dialog.hide()
	quit_dialog.hide()
	hide()
	toggled.emit(false)


## Hides the menu's panel while the settings window is over it; the game stays dimmed and paused.
func show_buttons(shown: bool) -> void:
	center.visible = shown
	if shown and visible:
		resume_button.grab_focus()


func _ask(dialog: ConfirmationDialog) -> void:
	dialog.popup_centered()
	dialog.get_cancel_button().grab_focus() # A stray Enter must not end the run.
