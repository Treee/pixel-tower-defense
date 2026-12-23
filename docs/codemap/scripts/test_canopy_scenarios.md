# test_canopy_scenarios

`test/scenarios/test_canopy_scenarios.gd` · extends [ScenarioTest](ScenarioTest.md)

Tree crowns (surface world phase 4, 2026-12-22; DESIGN.md "Phase 4 as built"): crowns grow round the trunks on the map (painted ones too) and go when their trunk is dug out. Looks only, so this checks where crowns are, not how they look (that's an MCP look).

## Methods

- `test_crowns_grow_round_painted_trunks() -> void`
- `test_a_dug_out_trunk_loses_its_crown() -> void`

## Private methods

`_area_at`

## Uses

[BuildingCatalog](BuildingCatalog.md), [BuildingLayout](BuildingLayout.md), [PixelMaterial](PixelMaterial.md), [ScenarioTest](ScenarioTest.md)
