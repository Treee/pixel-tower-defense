# PowerLayer

`game/overlays/power_layer.gd` · extends [OverlayLayer](OverlayLayer.md)

Build speed (DESIGN.md "Overlays", "Remote build power"): where the relays speed up building and repair. Filled where a working relay (the core or a built transmitter) helps, paler the more build rate adds up there; outlined and striped where only a transmitter blueprint will once built; near black with pale stripes where the only relays in reach are dark (knocked out by an EMP); clear where a site has only its own rate. Read again only when the relays or their rates change.

## Properties

- `grid: PackedByteArray = PackedByteArray()`: The last grid (a Cover per cell, row by row), and the build rate the working relays add in each cell, for the tooltip.
- `rates: PackedFloat32Array = PackedFloat32Array()`

## Constants

- `CELL: float = 4.0`: World pixels per field pixel. 4: a 28 px reach covers ~150 cells.
- `FULL_RATE: float = 40.0`: Added build rate (per second) that reaches the ramp's last color.

## Enums

- `Cover { NONE, PLANNED, DARK, POWERED }`: What a cell holds, best first: the order they win in.

## Methods

- `_init(buildings: Buildings = null, world_size: int = 0) -> void`
- `use_palette(palette: OverlayPalette) -> void`
- `shown(on: bool) -> void`
- `field() -> Image`
- `value_at(at: Vector2) -> String`
- `static cover_text(cover: int, rate: float) -> String`: The tooltip line for a cell holding *cover* where a lone job gets *rate* build power per second now.
- `static rate_grid(relays: Array[Vector3], reach: float, size: int, cell_px: float) -> PackedFloat32Array`: The build rate added per cell on a *size*² grid of *cell_px* cells: each relay (x, y in world pixels, z its rate) adds its rate to every cell whose middle lies within *reach*.
- `static coverage_grid(relays: Array[Vector3], reach: float, size: int, cell_px: float) -> PackedByteArray`: Cover per cell on a *size*² grid of *cell_px* cells: each relay (x, y in world pixels, z a Cover) marks every cell whose middle lies within *reach*; where relays overlap the higher Cover wins (powered over dark over planned).
- `static to_image(grid: PackedByteArray, size: int, colors: Gradient, rates: PackedFloat32Array = PackedFloat32Array()) -> Image`: The grid as a picture: NONE clear, POWERED along *colors* by the build rate that adds up there (*rates*; without them the first color), PLANNED and DARK as OverlayPalette's patterns.

## Private methods

`_on_edge`

## Uses

[BuildingCatalog](BuildingCatalog.md), [BuildingLayout](BuildingLayout.md), [Buildings](Buildings.md), [Network](Network.md), [OverlayLayer](OverlayLayer.md), [OverlayPalette](OverlayPalette.md)

## Used by

[Main](Main.md)

## Tested by

[test_overlays](test_overlays.md), [test_power_scenarios](test_power_scenarios.md)
