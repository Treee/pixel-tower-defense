# bench_overlay_scenarios

`test/scenarios/bench_overlay_scenarios.gd` · extends [ScenarioTest](ScenarioTest.md)

What the map overlays cost, on the full map: Firepower with about 500 turrets, Enemy routes with its readback of the distance field, and which burrows Enemy routes finds a way from. Reports numbers.

## Constants

- `MEASURE_SECONDS: float = 10.0`: Real seconds measured per phase (the overlays refresh in real time, and a run is faster than that), and rebuilds or readbacks timed on their own.

Also: `TURRET_COUNT: int = 500`, `TURRETS: Array[int]`, `STEP: float = 8.0`, `SEEDS: Array[int] = [4242, 11, 987, 1, 2, 3, 5, 77, 1234, 31337]`, `ROUNDS: int = 10`

## Methods

- `before_each() -> void`
- `test_firepower_cost_at_500_turrets() -> void`
- `test_routes_cost_on_the_surface() -> void`
- `test_burrows_with_and_without_a_route() -> void`

## Private methods

`_measure_real`, `_timing`, `_untraced`

## Uses

[BuildingCatalog](BuildingCatalog.md), [BuildingLayout](BuildingLayout.md), [FirepowerLayer](FirepowerLayer.md), [FrameCosts](FrameCosts.md), [FrameStats](FrameStats.md), [GpuWorld](GpuWorld.md), [NestDirector](NestDirector.md), [RoutesLayer](RoutesLayer.md), [ScenarioTest](ScenarioTest.md)
