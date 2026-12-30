# RoutesLayer

`game/overlays/routes_layer.gd` · extends [OverlayLayer](OverlayLayer.md)

Enemy routes (DESIGN.md "Overlays"): the way ground enemies walk from each nest and den to the core, traced down the flow field the way they steer (to the cheapest of the 8 neighboring cells, no corner cutting past a blocked one). Redder where more burrows' routes share a path; chevrons along it point toward the core. Shows the true field only: big waves split over the alternate routes too, and diggers and flyers follow fields of their own. Traced and painted on a worker thread (about 20 ms on the full map) once the flow field is read.

## Properties

- `counts: PackedByteArray = PackedByteArray()`: Burrows' routes per flow cell (row by row), from the last trace, for the tooltip.

## Constants

- `MANY: int = 4`: Burrows sharing a path that reach the ramp's last color.
- `HALO_ALPHA: float = 0.35`: The soft edge round a route, so it still shows on the minimap.
- `CHEVRON_EVERY: int = 10`: Cells between two chevrons along a route.
- `MAX_STEPS: int = 4096`: Longest route traced, in cells (the full map's flow grid is 512 on a side).

## Methods

- `_init(world: GpuWorld = null) -> void`
- `use_palette(palette: OverlayPalette) -> void`
- `shown(on: bool) -> void`
- `field() -> Image`: Asks for the flow field; the picture follows in built_field() some frames after it arrives.
- `value_at(at: Vector2) -> String`
- `static route_text(sources: Vector2i, fronts: bool = false) -> String`: The tooltip line for a cell on the routes of *sources*.x nests (or fronts, with *fronts*) and .y dens.
- `draw_marks(canvas: CanvasItem) -> void`
- `static chevron_lines(paths: Array[PackedInt32Array], size: int, c: float) -> PackedVector2Array`: The chevrons along *paths* (cells of *c* world px on a *size*² grid) as line segments, two per chevron, pointing the way the route goes.
- `static trace_route(dist: PackedFloat32Array, size: int, start: Vector2i) -> PackedInt32Array`: The cells (index y * size + x) ground enemies walk from *start* to the core down the distance field *dist* (*size*² cells): each step to the cheapest of the 8 neighbors, not cutting a corner past a blocked cell, as agents.glsl steers. Ends where no neighbor is cheaper (the core, or a dead end); empty when *start* is off the grid or no path leads from it.
- `static to_image(route_counts: PackedByteArray, size: int, colors: Gradient) -> Image`: Routes per cell as a picture: a route cell colored along *colors* by how many share it, with a soft edge on the cells round it.

## Private methods

`_on_flow_read`, `_build`, `_take_build`, `_middle`, `_cheapest_neighbor`, `_inside`, `_at`

## Uses

[GpuWorld](GpuWorld.md), [OverlayLayer](OverlayLayer.md), [OverlayPalette](OverlayPalette.md)

## Used by

[Main](Main.md)

## Tested by

[bench_overlay_scenarios](bench_overlay_scenarios.md), [test_overlay_scenarios](test_overlay_scenarios.md), [test_overlays](test_overlays.md)
