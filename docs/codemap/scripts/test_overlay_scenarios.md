# test_overlay_scenarios

`test/scenarios/test_overlay_scenarios.gd` · extends [ScenarioTest](ScenarioTest.md)

Map overlays in the whole game (DESIGN.md "Overlays"): Enemy routes follow walls, Fighting heat shows every front, Firepower follows small changes in a big base. (Build speed under an EMP: test_power_scenarios.gd.)

## Constants

- `BURROW: Vector2 = Vector2(80, 0)`: A burrow stand-in east of the core, and a wall between them.
- `BIG_FRONT: Vector2 = Vector2(60, 0)`: A front with many guns and enemies, and one with a single gun and few.

Also: `WALL_X: int = 45`, `WALL_HALF: int = 50`, `SMALL_FRONT: Vector2 = Vector2(-60, 0)`

## Methods

- `test_routes_move_as_walls_go_up() -> void`
- `test_fighting_heat_shows_a_small_front_beside_a_big_one() -> void`
- `test_firepower_follows_one_gun_in_a_big_base() -> void`

## Private methods

`_paint_wall`, `_route_now`, `_detour`, `_named_at_the_wall`

## Uses

[BuildingCatalog](BuildingCatalog.md), [BuildingLayout](BuildingLayout.md), [FightingLayer](FightingLayer.md), [FirepowerLayer](FirepowerLayer.md), [PixelMaterial](PixelMaterial.md), [RoutesLayer](RoutesLayer.md), [ScenarioTest](ScenarioTest.md)
