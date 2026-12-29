# test_horde_flyer_scenarios

`test/scenarios/test_horde_flyer_scenarios.gd` · extends [ScenarioTest](ScenarioTest.md)

Pixel horde phase E, flyers (DESIGN.md "Phase E answers"): flyer stacks are the answer to a walled-in core: they fly over walls and buildings straight in, natural rock still stops them, and the Sprayer can't reach them while the other turrets can.

## Constants

- `TURRET_SPOT: Vector2 = Vector2(18, 8)`: A turret beside the lane east of the core and where the flock starts (as in the horde tests).

Also: `RING_RADIUS: float = 30.0`, `SPAWN: Vector2 = Vector2(0, -90)`, `FLOCK_SPOT: Vector2 = Vector2(64, 0)`, `TURRET_NAMES: Dictionary[int, String]`

## Methods

- `before_each() -> void`
- `test_flyers_cross_a_wall_ring_that_stops_walkers() -> void`
- `test_flyers_pass_over_a_packed_ground_stream() -> void`
- `test_rock_stops_flyers() -> void`
- `test_the_sprayer_cannot_reach_flyers_the_riveter_can() -> void`
- `test_flyers_cross_the_walls_of_an_armed_base() -> void`

## Private methods

`_tough_core`, `_flyer`, `_ring`, `_flyer_kills_by`

## Uses

[BuildingCatalog](BuildingCatalog.md), [BuildingLayout](BuildingLayout.md), [EnemyCatalog](EnemyCatalog.md), [EnemyVariant](EnemyVariant.md), [HordeLayer](HordeLayer.md), [PixelMaterial](PixelMaterial.md), [ScenarioTest](ScenarioTest.md)
