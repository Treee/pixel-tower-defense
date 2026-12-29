# test_horde_digger_scenarios

`test/scenarios/test_horde_digger_scenarios.gd` · extends [ScenarioTest](ScenarioTest.md)

Pixel horde diggers (DESIGN.md "Phase E answers", "Horde layers"): digger stacks spawn in the underground layer and tunnel hidden, under rock, walls and buildings alike, out of every turret's reach. Near a standing building or the core they surface (rock there breaks) and dig on as ground diggers: through the rock in their way, faster the fuller the stack. Plain stacks walk round rock.

## Constants

- `BAR: Rect2i = Rect2i(-24, -40, 49, 8)`: A stone bar across the way from the north, wide enough that walking round is a real detour.
- `RING_INNER: float = 15.0`: A stone ring round the core, inside the distance at which diggers come up: they surface in it.
- `TURRET_SPOT: Vector2 = Vector2(18, 8)`: A Riveter east of the core, and where hidden diggers start, in its range but far from it.

Also: `SPAWN: Vector2 = Vector2(0, -75)`, `RING_OUTER: float = 22.0`, `EAST_SPAWN: Vector2 = Vector2(64, 0)`

## Methods

- `before_each() -> void`
- `test_hidden_diggers_pass_under_rock_and_surface_near_the_core() -> void`
- `test_turrets_cannot_hit_hidden_diggers() -> void`
- `test_surfacing_diggers_break_out_through_rock() -> void`
- `test_plain_stacks_walk_round_the_rock() -> void`
- `test_a_fuller_stack_digs_faster() -> void`
- `test_a_dozen_riveters_round_the_core_stop_a_w11_digger_group() -> void`
- `test_diggers_tunnel_to_an_outpost_and_come_up_there() -> void`
- `test_many_hidden_diggers_stay_in_the_gpu_budget() -> void`

## Private methods

`_tough_core`, `_bar_rect`, `_paint_bar`, `_ring_rect`, `_paint_ring`, `_stone_in`, `_digger`, `_restart`

## Uses

[BuildingCatalog](BuildingCatalog.md), [BuildingInfo](BuildingInfo.md), [BuildingLayout](BuildingLayout.md), [EnemyCatalog](EnemyCatalog.md), [EnemyVariant](EnemyVariant.md), [PixelMaterial](PixelMaterial.md), [ScenarioTest](ScenarioTest.md)
