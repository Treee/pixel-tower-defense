# VentSpot

`game/data/vent_spot.gd` · extends `Resource`

One vent at an exact place on a map (TerrainSettings.vents; DESIGN.md "Gas vents").

## Properties

- `@export offset: Vector2i = Vector2i(40, 0)`: The vent's middle pixel, counted from the middle of the map (the core).
- `@export gas: Gas = Gas.POISON`
- `@export_range(0.0, 12.0) pocket_radius: float = 0.0`: Radius of the sealed pocket round it, in pixels (0 = only the vent).

## Constants

- `NONE: int = -1`: No vent (where a Gas is asked for).
- `GAS_NAMES: PackedStringArray = ["explosive gas", "poison gas"]`: Per Gas, its name in texts.

## Enums

- `Gas { EXPLOSIVE, POISON }`: What a vent leaks. Rates and how long the gas lasts live in pockets.glsl and world_step.glsl.

## Used by

[BuildController](BuildController.md), [BuildingInfo](BuildingInfo.md), [Buildings](Buildings.md), [GpuWorld](GpuWorld.md), [InspectorText](InspectorText.md), [Main](Main.md), [PlayerActions](PlayerActions.md), [SurfaceLayout](SurfaceLayout.md), [TerrainSettings](TerrainSettings.md), [WorldMasks](WorldMasks.md)

## Tested by

[test_extractor_scenarios](test_extractor_scenarios.md), [test_pocket_scenarios](test_pocket_scenarios.md), [test_surface_layout](test_surface_layout.md), [test_undiscovered_scenarios](test_undiscovered_scenarios.md)
