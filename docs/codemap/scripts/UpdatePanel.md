# UpdatePanel

`game/ui/update_panel.gd` · extends `VBoxContainer`

The settings window's update row: this build's version, what the Updater found, and one button that checks, updates or retries. It only reads the Updater autoload and redraws on its state_changed signal (plus the progress bar while downloading).

## Properties

- `@onready version_label: Label = %VersionLabel`
- `@onready status_label: Label = %StatusLabel`
- `@onready action_button: Button = %ActionButton`
- `@onready progress_bar: ProgressBar = %ProgressBar`

## Private methods

`_ready`, `_process`, `_on_action`, `_refresh`

## In scenes and resources

- `game/ui/update_panel.tscn` node `.` (VBoxContainer)

## Uses

[GameUpdater](GameUpdater.md)
