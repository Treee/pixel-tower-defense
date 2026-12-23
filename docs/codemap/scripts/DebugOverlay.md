# DebugOverlay

`prototype/perf/debug_overlay.gd` · extends `CanvasLayer`

Shows performance numbers and controls for the perf prototype, and the max-FPS slider.

## Signals

- `max_fps_changed(fps: int)`: The player moved the max-FPS slider. 0 means unlimited.

## Properties

- `@onready stats_label: Label = %StatsLabel`
- `@onready fps_label: Label = %FpsLabel`
- `@onready fps_slider: HSlider = %FpsSlider`

## Constants

- `GPU_AVERAGE_WEIGHT: float = 0.01`: How quickly the averaged GPU time follows new readings (per reading; ~1 s window at 120 FPS).

Also: `REFRESH_SECONDS: float = 0.25`

## Methods

- `max_fps() -> int`: The slider's current cap in frames per second; 0 means unlimited (the slider's top stop).
- `set_gpu_ms(gpu_ms: float) -> void`
- `set_info(agents: int, turrets: int, world_size: int, brush_name: String, brush_radius: int) -> void`
- `set_extra(text: String) -> void`
- `set_report(lines: PackedStringArray) -> void`: Shows a per-wave tuning readout under the stats, one line per wave.

## Private methods

`_ready`, `_process`, `_on_fps_slider_changed`, `_refresh`

## In scenes and resources

- `game/ui/debug_overlay.tscn` node `.` (CanvasLayer)
- `prototype/perf/perf_prototype.tscn` node `DebugOverlay` (CanvasLayer)

## Used by

[Main](Main.md), [perf_prototype](perf_prototype.md)
