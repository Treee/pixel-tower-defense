class_name DebugOverlay
extends CanvasLayer
## Shows performance numbers and controls for the perf prototype, and the max-FPS slider.

## The player moved the max-FPS slider. 0 means unlimited.
signal max_fps_changed(fps: int)

const REFRESH_SECONDS: float = 0.25
## How quickly the averaged GPU time follows new readings (per reading; ~1 s window at 120 FPS).
const GPU_AVERAGE_WEIGHT: float = 0.01

var _gpu_ms: float = -1.0
## Smoothed GPU time per tick: single ticks vary too much to compare settings.
var _gpu_avg_ms: float = -1.0
var _agents: int = 0
var _turrets: int = 0
var _world_size: int = 0
var _brush_name: String = ""
var _brush_radius: int = 0
## A scene's own line of switches under the controls (the perf scene: bullets, spiral kind).
var _extra: String = ""
var _since_refresh: float = 0.0
## Per-wave tuning lines (the game sets these; the perf scene leaves them empty).
var _report: PackedStringArray = PackedStringArray()

@onready var stats_label: Label = %StatsLabel
@onready var fps_label: Label = %FpsLabel
@onready var fps_slider: HSlider = %FpsSlider


func _ready() -> void:
	fps_slider.value_changed.connect(_on_fps_slider_changed)
	_on_fps_slider_changed(fps_slider.value)


## The slider's current cap in frames per second; 0 means unlimited (the slider's top stop).
func max_fps() -> int:
	return 0 if fps_slider.value >= fps_slider.max_value else int(fps_slider.value)


func set_gpu_ms(gpu_ms: float) -> void:
	_gpu_ms = gpu_ms
	_gpu_avg_ms = gpu_ms if _gpu_avg_ms < 0.0 else lerpf(_gpu_avg_ms, gpu_ms, GPU_AVERAGE_WEIGHT)


func set_info(agents: int, turrets: int, world_size: int, brush_name: String, brush_radius: int) -> void:
	_agents = agents
	_turrets = turrets
	_world_size = world_size
	_brush_name = brush_name
	_brush_radius = brush_radius
	_refresh()


func set_extra(text: String) -> void:
	_extra = text
	_refresh()


## Shows a per-wave tuning readout under the stats, one line per wave.
func set_report(lines: PackedStringArray) -> void:
	_report = lines
	_refresh()


func _process(delta: float) -> void:
	_since_refresh += delta
	if _since_refresh >= REFRESH_SECONDS:
		_since_refresh = 0.0
		_refresh()


func _on_fps_slider_changed(_value: float) -> void:
	var fps: int = max_fps()
	fps_label.text = "Max FPS unlimited" if fps == 0 else "Max FPS %d" % fps
	max_fps_changed.emit(fps)


func _refresh() -> void:
	var gpu_text: String = "n/a" if _gpu_ms < 0.0 else "%.2f ms (avg %.2f)" % [_gpu_ms, _gpu_avg_ms]
	stats_label.text = "\n".join([
		"FPS %d   frame %.2f ms   sim GPU %s per tick" % [
			Engine.get_frames_per_second(), Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, gpu_text],
		"Agents %d   Turrets %d   World %d x %d px" % [_agents, _turrets, _world_size, _world_size],
		"Brush %s (r %d)" % [_brush_name, _brush_radius],
		"WASD pan · wheel zoom · LMB paint · RMB wall · Q/E brush · [ ] size",
		"= / - agents x2 · . / , turrets x2 · F flow view · R new world",
	])
	if not _extra.is_empty():
		stats_label.text += "\n" + _extra
	if not _report.is_empty():
		stats_label.text += "\n\nWaves (enemies, HP | kills, core | fight, turrets | economy):\n" + "\n".join(_report)
