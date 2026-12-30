# test_surface_scenarios

`test/scenarios/test_surface_scenarios.gd` · extends [ScenarioTest](ScenarioTest.md)

The surface world (main.tscn's default map since 2026-12-22; DESIGN.md "Surface world and biomes"): biome regions on the GPU match the plan, Meadow round the core, and enemies enter at one front on the map's edge with a path to the core, on a few seeds.

## Constants

`SEEDS: Array[int] = [4242, 11, 987]`

## Methods

- `before_each() -> void`
- `test_one_front_on_the_edge_seed_a() -> void`
- `test_one_front_on_the_edge_seed_b() -> void`
- `test_one_front_on_the_edge_seed_c() -> void`
- `test_biomes_on_the_map_follow_the_plan() -> void`
- `test_every_biome_has_its_own_floor_decoration() -> void`
- `test_fire_leaves_scorch_marks() -> void`
- `test_scorch_marks_fade() -> void`
- `test_noise_is_off() -> void`
- `test_the_flow_starts_early() -> void`
- `test_the_bot_plays_without_nests() -> void`

## Private methods

`_one_front_on_the_edge`, `_without_dens`, `_scorch_strength`

## Uses

[BiomeCatalog](BiomeCatalog.md), [BuildingCatalog](BuildingCatalog.md), [BuildingLayout](BuildingLayout.md), [DecoCatalog](DecoCatalog.md), [DenDirector](DenDirector.md), [EnemyCatalog](EnemyCatalog.md), [FrontDirector](FrontDirector.md), [PixelMaterial](PixelMaterial.md), [ScenarioTest](ScenarioTest.md), [SurfaceLayout](SurfaceLayout.md)
