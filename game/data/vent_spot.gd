class_name VentSpot
extends Resource
## One vent at an exact place on a map (TerrainSettings.vents; DESIGN.md "Gas vents").

## What a vent leaks. Rates and how long the gas lasts live in pockets.glsl and world_step.glsl.
enum Gas { EXPLOSIVE, POISON }
## No vent (where a Gas is asked for).
const NONE: int = -1
## Per Gas, its name in texts.
const GAS_NAMES: PackedStringArray = ["explosive gas", "poison gas"]

## The vent's middle pixel, counted from the middle of the map (the core).
@export var offset: Vector2i = Vector2i(40, 0)
@export var gas: Gas = Gas.POISON
## Radius of the sealed pocket round it, in pixels (0 = only the vent).
@export_range(0.0, 12.0) var pocket_radius: float = 0.0
