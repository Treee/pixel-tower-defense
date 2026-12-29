# test_combat_scenarios

`test/scenarios/test_combat_scenarios.gd` · extends [ScenarioTest](ScenarioTest.md)

Fighting in a real game: turrets get ammo through the network and kill what comes, an undefended core gets hurt, kills drop rubble. The enemies are pixel horde Swarm, as waves send them (phase D). Elements and damage per hit are tested on still targets in test_target_scenarios.gd.

## Constants

- `SECOND_GUN_SPOT: Vector2 = Vector2(20, 10)`: A second gun beside it: one alone kills about 3 of a group before the rest get past it.
- `SPAWN_SPOT: Vector2 = Vector2(36, 0)`: Where test enemies appear: east of the core, in the gun's reach (gun range 20).

Also: `GUN_SPOT: Vector2 = Vector2(20, 0)`

## Methods

- `test_guns_get_ammo_and_kill_a_group() -> void`
- `test_an_undefended_core_gets_hurt() -> void`

## Private methods

`_armed_gun`

## Uses

[BuildingCatalog](BuildingCatalog.md), [BuildingLayout](BuildingLayout.md), [PixelMaterial](PixelMaterial.md), [ScenarioTest](ScenarioTest.md)
