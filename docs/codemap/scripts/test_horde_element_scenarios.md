# test_horde_element_scenarios

`test/scenarios/test_horde_element_scenarios.gd` · extends [ScenarioTest](ScenarioTest.md)

Pixel horde phase E, element kinds (docs/pixel_horde_plan.md; DESIGN.md "Phase E answers"): element Swarm comes as its own horde kind, at most 32 a pixel; kills set off the element's death effect by chance (fire ground, EMP), not on every kill; two kinds spawned at one spot both come out whole.

## Constants

`TURRET_SPOT: Vector2 = Vector2(18, 8)`, `HORDE_SPOT: Vector2 = Vector2(64, 0)`

## Methods

- `before_each() -> void`
- `test_element_stacks_hold_at_most_32() -> void`
- `test_two_kinds_at_one_spot_both_come_out_whole() -> void`
- `test_fire_kills_light_some_ground_not_all() -> void`
- `test_electric_kills_set_off_emps() -> void`
- `test_an_electric_stream_does_not_stun_lock_a_base() -> void`

## Private methods

`_tough_core`, `_armed`

## Uses

[BuildingCatalog](BuildingCatalog.md), [BuildingLayout](BuildingLayout.md), [ElementCatalog](ElementCatalog.md), [PixelMaterial](PixelMaterial.md), [ScenarioTest](ScenarioTest.md)
