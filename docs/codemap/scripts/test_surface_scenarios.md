# test_surface_scenarios

`test/scenarios/test_surface_scenarios.gd` · extends [ScenarioTest](ScenarioTest.md)

The surface world (main.tscn's default map since 2026-12-22; DESIGN.md "Surface world and biomes"): biome regions on the GPU match the plan, Meadow round the core, and every nest stands in a clearing on open ground with a path to the core, on a few seeds.

## Constants

`SEEDS: Array[int] = [4242, 11, 987]`

## Methods

- `before_each() -> void`
- `test_nests_reach_the_core_seed_a() -> void`
- `test_nests_reach_the_core_seed_b() -> void`
- `test_nests_reach_the_core_seed_c() -> void`
- `test_biomes_on_the_map_follow_the_plan() -> void`
- `test_every_biome_has_its_own_floor_decoration() -> void`
- `test_fire_leaves_scorch_marks() -> void`
- `test_scorch_marks_fade() -> void`
- `test_noise_is_off() -> void`
- `test_the_flow_starts_early() -> void`

## Private methods

`_nests_reach_the_core`, `_scorch_strength`

## Uses

[BiomeCatalog](BiomeCatalog.md), [BuildingCatalog](BuildingCatalog.md), [BuildingLayout](BuildingLayout.md), [DecoCatalog](DecoCatalog.md), [NestDirector](NestDirector.md), [PixelMaterial](PixelMaterial.md), [ScenarioTest](ScenarioTest.md), [SurfaceLayout](SurfaceLayout.md)
