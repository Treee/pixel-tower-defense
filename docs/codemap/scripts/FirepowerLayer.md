# FirepowerLayer

`game/overlays/firepower_layer.gd` · extends [OverlayLayer](OverlayLayer.md)

Firepower (DESIGN.md "Overlays"): raw damage per second that can reach each cell, every built turret's rough DPS (Buildings.turret_dps) added over its range, not split by element. Darkest where one weak gun reaches, palest where the most guns overlap. Read again only when the turrets change (count, DPS or place), so a quiet base costs nothing. The grid and its picture are built on a worker thread (about 12 ms for 500 turrets).

## Properties

- `grid: PackedFloat32Array = PackedFloat32Array()`: The last grid (DPS per cell, row by row) and its highest cell, for the legend.
- `highest: float = 0.0`

## Constants

- `CELL: float = 4.0`: World pixels per field pixel. 4: a 23 px gun covers ~110 cells.

## Methods

- `_init(buildings: Buildings = null, world_size: int = 0) -> void`
- `use_palette(palette: OverlayPalette) -> void`
- `shown(on: bool) -> void`
- `field() -> Image`
- `value_at(at: Vector2) -> String`
- `static firepower_grid(turrets: Array[Vector4], size: int, cell_px: float) -> PackedFloat32Array`: DPS per cell on a *size*² grid of *cell_px* cells: each turret (x, y, range, dps in world pixels) adds its dps to every cell whose middle lies within its range.
- `static to_image(values: PackedFloat32Array, size: int, top: float, colors: Gradient) -> Image`: The grid as a picture: empty cells clear, the rest colored along *colors* by the square root of their share of *top* (so a lone gun still shows next to a kill zone).

## Private methods

`_build`, `_take_build`

## Uses

[BuildingCatalog](BuildingCatalog.md), [BuildingLayout](BuildingLayout.md), [Buildings](Buildings.md), [OverlayLayer](OverlayLayer.md), [OverlayPalette](OverlayPalette.md)

## Used by

[Main](Main.md)

## Tested by

[bench_overlay_scenarios](bench_overlay_scenarios.md), [test_overlay_scenarios](test_overlay_scenarios.md), [test_overlays](test_overlays.md)
