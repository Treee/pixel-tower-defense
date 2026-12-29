# PowerLayer

`game/overlays/power_layer.gd` · extends [OverlayLayer](OverlayLayer.md)

Build speed (DESIGN.md "Overlays", "Remote build power"): where the relays speed up building and repair. Green where a working relay (the core or a built transmitter) helps, stronger the more build rate adds up there; blue where only a transmitter blueprint will once built; red where the only relays in reach are dark (knocked out by an EMP); clear where a site has only its own rate. Read again only when the relays or their rates change.

## Properties

- `grid: PackedByteArray = PackedByteArray()`: The last grid (a Cover per cell, row by row), and the build rate the working relays add in each cell, for the tooltip.
- `rates: PackedFloat32Array = PackedFloat32Array()`

## Constants

- `CELL: float = 4.0`: World pixels per field pixel. 4: a 28 px reach covers ~150 cells.
- `FULL_RATE: float = 40.0`: Added build rate (per second) at which the green is strongest, and how faint it starts.

Also: `COLORS: Dictionary[int, Color]`, `MIN_ALPHA: float = 0.14`, `MAX_ALPHA: float = 0.42`

## Enums

- `Cover { NONE, PLANNED, DARK, POWERED }`: What a cell holds, best first: the order the colors win in.

## Methods

- `_init(buildings: Buildings = null, world_size: int = 0) -> void`
- `shown(on: bool) -> void`
- `field() -> Image`
- `value_at(at: Vector2) -> String`
- `static cover_text(cover: int, rate: float) -> String`: The tooltip line for a cell holding *cover* where a lone job gets *rate* build power per second now.
- `static rate_grid(relays: Array[Vector3], reach: float, size: int, cell_px: float) -> PackedFloat32Array`: The build rate added per cell on a *size*² grid of *cell_px* cells: each relay (x, y in world pixels, z its rate) adds its rate to every cell whose middle lies within *reach*.
- `static coverage_grid(relays: Array[Vector3], reach: float, size: int, cell_px: float) -> PackedByteArray`: Cover per cell on a *size*² grid of *cell_px* cells: each relay (x, y in world pixels, z a Cover) marks every cell whose middle lies within *reach*; where relays overlap the higher Cover wins (powered over dark over planned).
- `static to_image(grid: PackedByteArray, size: int, rates: PackedFloat32Array = PackedFloat32Array()) -> Image`: The grid as a picture: each Cover in its color, NONE clear; with *rates*, the green is stronger where more build rate adds up.

## Uses

[BuildingCatalog](BuildingCatalog.md), [BuildingLayout](BuildingLayout.md), [Buildings](Buildings.md), [Network](Network.md), [OverlayLayer](OverlayLayer.md)

## Used by

[Main](Main.md)

## Tested by

[test_overlays](test_overlays.md), [test_power_scenarios](test_power_scenarios.md)
