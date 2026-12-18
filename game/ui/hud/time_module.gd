class_name TimeModule
extends PanelContainer
## The time tab, centered under the wave strip: settings, slower, play/pause, faster and the
## game speed, then the wave state (the break's countdown or the enemies left) with a button
## to start the next wave early. Shows what it's told; reports clicks with signals.

signal play_pause_pressed
## -1 slower, +1 faster.
signal speed_step_pressed(direction: int)
signal next_wave_pressed
signal settings_pressed

## Vertical padding inside the tab, kept small so it takes little of the screen.
const PAD_Y: float = 1.0

var _break_left: float = 0.0
var _wave: int = 0

@onready var play_button: Button = %PlayButton
@onready var slower_button: Button = %SlowerButton
@onready var speed_label: Label = %SpeedLabel
@onready var faster_button: Button = %FasterButton
@onready var wave_label: Label = %WaveLabel
@onready var state_label: Label = %StateLabel
@onready var next_wave_button: Button = %NextWaveButton
@onready var settings_button: Button = %SettingsButton


func _ready() -> void:
	var style: StyleBox = get_theme_stylebox(&"panel").duplicate()
	style.content_margin_top = PAD_Y
	style.content_margin_bottom = PAD_Y
	add_theme_stylebox_override(&"panel", style)
	slower_button.icon = UiIcons.symbol(&"slower")
	faster_button.icon = UiIcons.symbol(&"faster")
	next_wave_button.icon = UiIcons.symbol(&"skip")
	settings_button.icon = UiIcons.symbol(&"gear")
	play_button.pressed.connect(play_pause_pressed.emit)
	slower_button.pressed.connect(speed_step_pressed.emit.bind(-1))
	faster_button.pressed.connect(speed_step_pressed.emit.bind(1))
	next_wave_button.pressed.connect(next_wave_pressed.emit)
	settings_button.pressed.connect(settings_pressed.emit)
	show_time(true, 1.0)


func _process(delta: float) -> void:
	if _break_left > 0.0:
		_break_left = maxf(_break_left - delta, 0.0)
		state_label.text = "in %d s" % ceili(_break_left)


func show_time(paused: bool, speed: float) -> void:
	play_button.icon = UiIcons.symbol(&"play" if paused else &"pause")
	play_button.tooltip_text = "Play (Space)" if paused else "Pause (Space)"
	speed_label.text = "%s×" % String.num(speed, 1).trim_suffix(".0")
	speed_label.modulate.a = 0.5 if paused else 1.0


## A break before wave [param next] for [param seconds].
func show_break(next: int, seconds: float) -> void:
	_break_left = seconds
	wave_label.text = "Wave %d" % next
	state_label.text = "in %d s" % ceili(seconds)
	next_wave_button.visible = true


func show_wave(wave: int) -> void:
	_wave = wave
	_break_left = 0.0
	wave_label.text = "Wave %d" % wave
	next_wave_button.visible = false


func set_enemies(remaining: int) -> void:
	if _break_left <= 0.0:
		state_label.text = "%d left" % remaining


func stop() -> void:
	_break_left = 0.0
	next_wave_button.visible = false
