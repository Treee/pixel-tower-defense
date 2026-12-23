# TimeModule

`game/ui/hud/time_module.gd` · extends `PanelContainer`

The time tab, centered under the wave strip: settings, slower, play/pause, faster and the game speed, then the wave state (the break's countdown or the enemies left) with a button to start the next wave early. Shows what it's told; reports clicks with signals.

## Signals

- `play_pause_pressed`
- `speed_step_pressed(direction: int)`: -1 slower, +1 faster.
- `next_wave_pressed`
- `settings_pressed`

## Properties

- `@onready play_button: Button = %PlayButton`
- `@onready slower_button: Button = %SlowerButton`
- `@onready speed_label: Label = %SpeedLabel`
- `@onready faster_button: Button = %FasterButton`
- `@onready wave_label: Label = %WaveLabel`
- `@onready state_label: Label = %StateLabel`
- `@onready next_wave_button: Button = %NextWaveButton`
- `@onready settings_button: Button = %SettingsButton`

## Constants

- `PAD_Y: float = 1.0`: Vertical padding inside the tab, kept small so it takes little of the screen.

## Methods

- `show_time(paused: bool, speed: float) -> void`
- `show_break(next: int, seconds: float) -> void`: A break before wave *next* for *seconds*.
- `show_wave(wave: int) -> void`
- `set_enemies(remaining: int) -> void`
- `stop() -> void`

## Private methods

`_ready`, `_process`

## In scenes and resources

- `game/ui/hud/time_module.tscn` node `.` (PanelContainer)

## Uses

[UiIcons](UiIcons.md)

## Used by

[FloatingHud](FloatingHud.md)

## Tested by

[test_floating_hud](test_floating_hud.md)
