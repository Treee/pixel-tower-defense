class_name FrameStats
extends RefCounted
## Collects per-frame costs (microseconds per part, as FrameCosts reports them) over many frames
## and summarizes each part: median, 95th percentile, worst, mean. Scenario tests measure
## performance with it (2026-12-16). A part missing from a frame counts as 0 in that frame.

## The whole frame's real time, sampled alongside the parts.
const FRAME: StringName = &"frame"

var _samples: Dictionary[StringName, PackedInt32Array] = {}
var _frames: int = 0


## Adds one frame: [param costs] part -> microseconds, and [param frame_usec] the frame's real
## length (negative = not known; FRAME then isn't sampled).
func add(costs: Dictionary[StringName, int], frame_usec: int = -1) -> void:
	for part: StringName in costs:
		if not _samples.has(part):
			var zeros: PackedInt32Array = PackedInt32Array()
			zeros.resize(_frames) # Frames before this part showed up cost it nothing.
			_samples[part] = zeros
	for part: StringName in _samples:
		if part != FRAME:
			_samples[part].append(costs.get(part, 0))
	if frame_usec >= 0:
		if not _samples.has(FRAME):
			_samples[FRAME] = PackedInt32Array()
		_samples[FRAME].append(frame_usec)
	_frames += 1


func frame_count() -> int:
	return _frames


func parts() -> Array[StringName]:
	return _samples.keys()


## The [param share] percentile of [param part] in milliseconds (0.5 = median, 0.95, 1.0 =
## worst); 0 for a part never seen.
func percentile_ms(part: StringName, share: float) -> float:
	var values: PackedInt32Array = _samples.get(part, PackedInt32Array())
	if values.is_empty():
		return 0.0
	var sorted: PackedInt32Array = values.duplicate()
	sorted.sort()
	var index: int = clampi(ceili(share * sorted.size()) - 1, 0, sorted.size() - 1)
	return sorted[index] / 1000.0


func median_ms(part: StringName) -> float:
	return percentile_ms(part, 0.5)


func p95_ms(part: StringName) -> float:
	return percentile_ms(part, 0.95)


func max_ms(part: StringName) -> float:
	return percentile_ms(part, 1.0)


func mean_ms(part: StringName) -> float:
	var values: PackedInt32Array = _samples.get(part, PackedInt32Array())
	if values.is_empty():
		return 0.0
	var total: int = 0
	for value: int in values:
		total += value
	return total / 1000.0 / values.size()


## A table of every part whose worst frame reached [param min_ms], costliest median first:
## "part  median  p95  max  (ms)".
func report(min_ms: float = 0.1) -> String:
	var shown: Array[StringName] = []
	for part: StringName in _samples:
		if max_ms(part) >= min_ms:
			shown.append(part)
	shown.sort_custom(func(a: StringName, b: StringName) -> bool: return median_ms(a) > median_ms(b))
	var lines: PackedStringArray = ["%-24s %8s %8s %8s   (ms, %d frames)" % ["part", "median", "p95", "max", _frames]]
	for part: StringName in shown:
		lines.append("%-24s %8.2f %8.2f %8.2f" % [part, median_ms(part), p95_ms(part), max_ms(part)])
	return "\n".join(lines)
