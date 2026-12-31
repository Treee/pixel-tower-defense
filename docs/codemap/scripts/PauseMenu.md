# PauseMenu

`game/ui/pause_menu.gd` · extends `Control`

The Esc menu: Resume, Settings, Restart run and Quit game over a dimmed game. It only shows itself and announces what was picked; Main pauses the game while it is open and does the rest. While open it keeps mouse and keys from the game: the dimmed background takes the mouse, and keys the menu itself doesn't use stop here.

## Signals

- `toggled(open: bool)`: The menu opened or closed.
- `settings_pressed`: The player wants the settings window (over this menu).
- `restart_confirmed`: The player confirmed starting a new run.
- `quit_confirmed`: The player confirmed quitting the game.

## Properties

- `@onready center: Control = %Center`
- `@onready resume_button: Button = %ResumeButton`
- `@onready settings_button: Button = %SettingsButton`
- `@onready restart_button: Button = %RestartButton`
- `@onready quit_button: Button = %QuitButton`
- `@onready restart_dialog: ConfirmationDialog = %RestartDialog`
- `@onready quit_dialog: ConfirmationDialog = %QuitDialog`

## Methods

- `open() -> void`
- `close() -> void`
- `show_buttons(shown: bool) -> void`: Hides the menu's panel while the settings window is over it; the game stays dimmed and paused.

## Private methods

`_ready`, `_unhandled_key_input`, `_ask`

## In scenes and resources

- `game/ui/pause_menu.tscn` node `.` (Control)

## Used by

[Hud](Hud.md)

## Tested by

[test_pause_menu](test_pause_menu.md)
