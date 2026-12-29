# test_extractor_scenarios

`test/scenarios/test_extractor_scenarios.gd` · extends [ScenarioTest](ScenarioTest.md)

Extractors on gas vents (#45; DESIGN.md "Extractor on gas vents"): built through the player's rules, they stop the leak and pay rubble; sold or wrecked, the vent leaks again, and a wreck lets out a burst of gas.

## Constants

`SPOTS: Dictionary[int, Vector2]`

## Methods

- `test_built_on_a_vent_it_pays_and_stops_the_leak() -> void`
- `test_sold_the_vent_leaks_again() -> void`
- `test_wrecked_it_lets_out_a_burst_that_fades() -> void`

## Private methods

`_area`, `_gas`, `_pockets`, `_start_with_vents`, `_middle`

## Uses

[BuildingCatalog](BuildingCatalog.md), [BuildingLayout](BuildingLayout.md), [DecoCatalog](DecoCatalog.md), [PixelMaterial](PixelMaterial.md), [ResourceCatalog](ResourceCatalog.md), [ScenarioTest](ScenarioTest.md), [VentSpot](VentSpot.md)
