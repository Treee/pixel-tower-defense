# test_horde_scenarios

`test/scenarios/test_horde_scenarios.gd` · extends [ScenarioTest](ScenarioTest.md)

The pixel horde (docs/pixel_horde_plan.md). Phase A: stacks flow down the flow field to the core without losing or doubling anyone, press on and bite buildings in their way, and stay cheap on the GPU at 1024² with many alive. Phase B: every turret kind kills stacks, kills are counted (spawned = alive + reached the core + killed), one blast kills several. Phase C: statuses and pushes on the ground: frozen stacks hold still, a shockwave opens a hole in a stream that refills, elemental shots leave their status where they land, the Sprayer wets and pushes, the Charge stamps a shockwave.

## Constants

- `HORDE_BUDGET_MS: float = 3.0`: GPU budget for the horde's passes at 200k alive (1024²), ms per tick.
- `TURRET_SPOT: Vector2 = Vector2(18, 8)`: Phase B: a turret beside the lane east of the core, and where the horde starts (it streams west past the turret to the core).

Also: `HORDE_SPOT: Vector2 = Vector2(64, 0)`, `TURRET_NAMES: Dictionary[int, String]`

## Methods

- `before_each() -> void`
- `test_horde_reaches_the_core_and_nobody_is_lost() -> void`
- `test_horde_bites_a_building_in_its_way() -> void`
- `test_horde_perf_at_scale() -> void`
- `test_every_turret_kind_kills_horde_stacks() -> void`
- `test_horde_kills_drop_rubble_and_nobody_is_lost() -> void`
- `test_one_blast_kills_several_horde_enemies() -> void`
- `test_frozen_horde_holds_still_then_walks_on() -> void`
- `test_a_shockwave_opens_a_hole_that_refills() -> void`
- `test_shots_leave_statuses_and_pushes_on_horde_ground() -> void`
- `test_a_waves_swarm_pours_out_of_its_nest_as_horde() -> void`
- `test_horde_swarm_counts_as_alive_for_the_waves() -> void`
- `test_a_dens_swarm_pours_out_round_it_as_horde() -> void`
- `test_more_riveters_kill_more_of_a_pack() -> void`

## Private methods

`_tough_core`, `_armed`, `_assert_conserved`, `_box`, `_stream_for`, `_leaves_on_horde`, `_open_nest`, `_horde_near`

## Uses

[BuildingCatalog](BuildingCatalog.md), [BuildingInfo](BuildingInfo.md), [BuildingLayout](BuildingLayout.md), [DenDirector](DenDirector.md), [ElementCatalog](ElementCatalog.md), [EnemyCatalog](EnemyCatalog.md), [EnemyVariant](EnemyVariant.md), [FrameStats](FrameStats.md), [GpuWorld](GpuWorld.md), [Main](Main.md), [PixelMaterial](PixelMaterial.md), [ScenarioTest](ScenarioTest.md), [StatusCatalog](StatusCatalog.md)
