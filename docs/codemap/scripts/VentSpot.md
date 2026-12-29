# VentSpot

`game/data/vent_spot.gd` · extends `Resource`

One vent at an exact place on a map (TerrainSettings.vents; DESIGN.md "Gas vents").

## Properties

- `@export offset: Vector2i = Vector2i(40, 0)`: The vent's middle pixel, counted from the middle of the map (the core).
- `@export gas: Gas = Gas.POISON`
- `@export_range(0.0, 12.0) pocket_radius: float = 0.0`: Radius of the sealed pocket round it, in pixels (0 = only the vent).

## Enums

- `Gas { EXPLOSIVE, POISON }`: What a vent leaks. Rates and how long the gas lasts live in pockets.glsl and world_step.glsl.

## Used by

[GpuWorld](GpuWorld.md), [SurfaceLayout](SurfaceLayout.md), [TerrainSettings](TerrainSettings.md)

## Tested by

[test_pocket_scenarios](test_pocket_scenarios.md), [test_surface_layout](test_surface_layout.md)
