# FrameCosts

`game/tools/frame_costs.gd` · extends `RefCounted`

CPU time per part of the game, summed over one frame, for finding lag spikes (2026-12-15). A part wraps its work: `var t: int = Time.get_ticks_usec()` ... `FrameCosts.add(&"name", t)`; main reads and clears the totals once a frame (take) and logs a frame that ran long. Static, so any node can report without a reference to another.

## Properties

- `static last: Dictionary[StringName, int] = {}`: The totals the last take() returned (one frame's), for scenario tests and other readers that come after main.

## Methods

- `static add(part: StringName, started_usec: int) -> void`: Adds the time since *started_usec* (a Time.get_ticks_usec() reading) to *part*.
- `static take() -> Dictionary[StringName, int]`: This frame's totals (part -> microseconds), and starts the next frame's.
- `static describe(costs: Dictionary[StringName, int], min_usec: int = 500) -> String`: The parts costing at least *min_usec*, biggest first: "bot 42.1 ms, buildings 3.0 ms".

## Used by

[BotPlayer](BotPlayer.md), [BuildController](BuildController.md), [Buildings](Buildings.md), [DenDirector](DenDirector.md), [GpuWorld](GpuWorld.md), [Hud](Hud.md), [Main](Main.md), [MapOverlays](MapOverlays.md), [WaveDirector](WaveDirector.md)

## Tested by

[bench_bot_scenarios](bench_bot_scenarios.md), [bench_noise_scenarios](bench_noise_scenarios.md), [bench_overlay_scenarios](bench_overlay_scenarios.md), [ScenarioTest](ScenarioTest.md), [test_frame_costs](test_frame_costs.md), [test_perf_scenarios](test_perf_scenarios.md)
