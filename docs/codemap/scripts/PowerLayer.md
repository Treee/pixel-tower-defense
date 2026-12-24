# PowerLayer

`game/overlays/power_layer.gd` · extends [OverlayLayer](OverlayLayer.md)

Power coverage (DESIGN.md "Overlays", "Power grid"): where the relays reach. Green where a working relay (the core or a built transmitter) powers, builds and repairs; blue where only a transmitter blueprint will reach once built (new buildings may already go there); red where the only relays in reach are dark (knocked out by an EMP). Read again only when the relays change or one goes dark or comes back.

## Properties

- `grid: PackedByteArray = PackedByteArray()`: The last grid (a Cover per cell, row by row), for the tooltip.

## Constants

- `CELL: float = 4.0`: World pixels per field pixel. 4: a 28 px reach covers ~150 cells.

Also: `COLORS: Dictionary[int, Color]`

## Enums

- `Cover { NONE, PLANNED, DARK, POWERED }`: What a cell holds, best first: the order the colors win in.

## Methods

- `_init(buildings: Buildings = null, world_size: int = 0) -> void`
- `shown(on: bool) -> void`
- `field() -> Image`
- `value_at(at: Vector2) -> String`
- `static cover_text(cover: int) -> String`: The tooltip line for a cell holding *cover*.
- `static coverage_grid(relays: Array[Vector3], reach: float, size: int, cell_px: float) -> PackedByteArray`: Cover per cell on a *size*² grid of *cell_px* cells: each relay (x, y in world pixels, z a Cover) marks every cell whose middle lies within *reach*; where relays overlap the higher Cover wins (powered over dark over planned).
- `static to_image(grid: PackedByteArray, size: int) -> Image`: The grid as a picture: each Cover in its color, NONE clear.

## Uses

[BuildingCatalog](BuildingCatalog.md), [BuildingLayout](BuildingLayout.md), [Buildings](Buildings.md), [Network](Network.md), [OverlayLayer](OverlayLayer.md)

## Used by

[Main](Main.md)

## Tested by

[test_overlays](test_overlays.md)
