# test_power_scenarios

`test/scenarios/test_power_scenarios.gd` · extends [ScenarioTest](ScenarioTest.md)

Remote build power in the whole game (DESIGN.md "Remote build power", user, 2026-12-28): build anywhere in sight; transmitters only speed up building and repair near them.

## Constants

- `GUN: Vector2 = Vector2(50, 18)`: In reach of RELAY only, out of its EMP.
- `ELECTRIC_SPOT: Vector2 = Vector2(55, 0)`: Against RELAY; its EMP (5 px + its body) stays clear of the gun.
- `NEAR_SPOT: Vector2 = Vector2(36, 0)`: In the core's sight, out of its reach (28).
- `FAR_SPOT: Vector2 = Vector2(44, 24)`: Out of the core's sight, in the sight of a gun at NEAR_SPOT with no rock between.

Also: `RELAY: Vector2 = Vector2(50, 0)`, `CORE_SIGHT: float = 40.0`

## Methods

- `test_buildings_go_anywhere_in_sight_and_build_themselves() -> void`
- `test_an_emp_on_a_transmitter_only_slows_the_work_near_it() -> void`

## Uses

[BuildingCatalog](BuildingCatalog.md), [BuildingLayout](BuildingLayout.md), [ElementCatalog](ElementCatalog.md), [EnemyCatalog](EnemyCatalog.md), [GpuWorld](GpuWorld.md), [Main](Main.md), [PowerLayer](PowerLayer.md), [ScenarioTest](ScenarioTest.md)
