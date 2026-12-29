# test_pocket_scenarios

`test/scenarios/test_pocket_scenarios.gd` · extends [ScenarioTest](ScenarioTest.md)

Hazard pockets and den hints (surface world phase 5, 2026-12-22; DESIGN.md "Phase 5 decisions"): sealed gas stays put until something opens it: a building standing on a floor pocket, fire, the horde trampling it, or the rock round a cavity being dug open. The default surface map has pockets of both gases that stay sealed on their own, and cracks round its dens.

## Constants

`POCKETS: Array[int]`

## Methods

- `test_floor_pocket_bursts_under_a_building() -> void`
- `test_rock_pocket_bursts_when_dug_open() -> void`
- `test_fire_sets_off_a_gas_pocket() -> void`
- `test_horde_tramples_a_pocket() -> void`
- `test_surface_map_has_sealed_pockets_and_den_cracks() -> void`
- `test_a_gas_pocket_blows_up_part_of_a_base() -> void`: A row of guns, the west half standing on explosive pockets (issue #4): the gas they let out meets a spark and takes that half; the guns past it stay whole.

## Private methods

`_count`, `_deco_count`, `_area_at`, `_lost_hp`

## Uses

[BuildingCatalog](BuildingCatalog.md), [BuildingLayout](BuildingLayout.md), [DecoCatalog](DecoCatalog.md), [PixelMaterial](PixelMaterial.md), [ScenarioTest](ScenarioTest.md)
