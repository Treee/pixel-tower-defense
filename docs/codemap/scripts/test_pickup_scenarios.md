# test_pickup_scenarios

`test/scenarios/test_pickup_scenarios.gd` · extends [ScenarioTest](ScenarioTest.md)

Transmitters picking up drops (2026-12-17, user: "a resource dropped should never be duplicated"; extractors until 2026-12-21). Transmitters with overlapping reach run side by side on the GPU; each must only count what it really took off the ground.

## Constants

- `PATCH_AT: Vector2 = Vector2(60.0, 0.0)`: Where the essence patch lies (the core's own pickup is off in tests).

Also: `PATCH_RADIUS: int = 4`, `UNITS_PER_PIXEL: int = 4`

## Methods

- `test_drops_lying_on_the_ground_keep_their_units() -> void`
- `test_overlapping_transmitters_never_count_a_drop_twice() -> void`
- `test_a_wave_boss_pays_its_essence() -> void`

## Uses

[BuildingCatalog](BuildingCatalog.md), [BuildingLayout](BuildingLayout.md), [ElementCatalog](ElementCatalog.md), [EnemyVariant](EnemyVariant.md), [PixelMaterial](PixelMaterial.md), [ResourceCatalog](ResourceCatalog.md), [ScenarioTest](ScenarioTest.md)
