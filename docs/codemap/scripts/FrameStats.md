# FrameStats

`game/tools/frame_stats.gd` · extends `RefCounted`

Collects per-frame costs (microseconds per part, as FrameCosts reports them) over many frames and summarizes each part: median, 95th percentile, worst, mean. Scenario tests measure performance with it (2026-12-16). A part missing from a frame counts as 0 in that frame.

## Constants

- `FRAME: StringName = &"frame"`: The whole frame's real time, sampled alongside the parts.

## Methods

- `add(costs: Dictionary[StringName, int], frame_usec: int = -1) -> void`: Adds one frame: *costs* part -> microseconds, and *frame_usec* the frame's real length (negative = not known; FRAME then isn't sampled).
- `frame_count() -> int`
- `parts() -> Array[StringName]`
- `percentile_ms(part: StringName, share: float) -> float`: The *share* percentile of *part* in milliseconds (0.5 = median, 0.95, 1.0 = worst); 0 for a part never seen.
- `median_ms(part: StringName) -> float`
- `p95_ms(part: StringName) -> float`
- `max_ms(part: StringName) -> float`
- `mean_ms(part: StringName) -> float`
- `report(min_ms: float = 0.1) -> String`: A table of every part whose worst frame reached *min_ms*, costliest median first: "part  median  p95  max  (ms)".

## Tested by

[bench_overlay_scenarios](bench_overlay_scenarios.md), [bench_scale_scenarios](bench_scale_scenarios.md), [ScenarioTest](ScenarioTest.md), [test_frame_stats](test_frame_stats.md), [test_horde_scenarios](test_horde_scenarios.md), [test_perf_scenarios](test_perf_scenarios.md)
