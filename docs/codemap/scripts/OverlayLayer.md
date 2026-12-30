# OverlayLayer

`game/overlays/overlay_layer.gd` · extends `RefCounted`

One map overlay (DESIGN.md "Overlays", user 2026-12-23): a data source and how it is drawn. A **field** is a picture with one pixel per cell (field() returns it, MapOverlays stretches it over the world); **marks** are drawn straight onto the overlay node (draw_marks: circles, lines, arrows). A layer can do both. Subclasses fill in the parts they use; MapOverlays shows the active one and the overlay drawer lists them with their legend. A field that takes long to build is built on a worker thread (start_build): field() returns null then, and MapOverlays takes the picture from built_field() in a later frame.

## Properties

- `id: StringName = &""`: Short unique name, kept in the preferences.
- `title: String = ""`: The name in the overlay drawer.
- `hint: String = ""`: One line under the legend: what the layer shows.
- `dev: bool = false`: Developer layers show only with Main.dev_tools(), in their own section of the drawer.
- `cell: float = 0.0`: World pixels per field pixel (each side); 0 for a layer without a field.
- `refresh_seconds: float = 1.0`: How often (real seconds) the field is read again and the marks redrawn while the layer is shown.
- `tint: Color = Color.WHITE`: Multiplied over the field picture (its alpha too).
- `animated: bool = false`: Marks that move by themselves (a flash, flow): redrawn every frame while shown.
- `ramp: Gradient`: The legend for a field: low to high along this gradient, labelled by legend_low and legend_high. Null: no ramp.
- `legend_low: String = ""`
- `legend_high: String = ""`
- `keys: Array[Dictionary] = []`: The legend for marks: one row each, [{color: Color, text: String}], or with picture: Texture2D in place of color for a pattern.

## Methods

- `use_palette(_palette: OverlayPalette) -> void`: Takes its colors from *_palette* (ramp and keys) and drops what it drew in the old ones. Called with the standard preset when a layer is made, and by MapOverlays when the player picks another.
- `field() -> Image`: The field as a picture (one pixel per cell, from the world's top left), or null when the layer has none, it hasn't changed since the last call, or a worker is building it now.
- `built_field(wait: bool = false) -> Image`: The picture a worker finished since the last call, or null. *wait*: blocks until the running build is done (for tests).
- `start_build(work: Callable) -> bool`: Runs *work* on a worker thread; what it returns goes to _take_build() on the main thread. False (and nothing started) while an earlier build still runs. *work* must be a static function with everything it reads bound to it: never nodes or the layer itself.
- `drop_build() -> void`: Marks a build that is still running or was never taken as out of date.
- `draw_marks(_canvas: CanvasItem) -> void`: Draws the layer's marks onto *canvas* (world pixels).
- `value_at(_at: Vector2) -> String`: One short line for the cursor tooltip: what the layer holds at *at* (a world position), such as "Firepower: 42 DPS". "" when it has nothing to say there. Asked only while the layer is shown, so it may read what field() last built.
- `static cell_index(at: Vector2, cell_px: float, size: int) -> int`: The index of the cell holding *at* on a *size*² grid of *cell_px* cells, row by row; -1 off the grid.
- `shown(_on: bool) -> void`: Called when the layer is shown (on true) or hidden (on false).

## Private methods

`_notification`, `_run_build`, `_take_build`

## Uses

[OverlayPalette](OverlayPalette.md)

## Used by

[BotLayer](BotLayer.md), [FightingLayer](FightingLayer.md), [FirepowerLayer](FirepowerLayer.md), [Hud](Hud.md), [Main](Main.md), [MapOverlays](MapOverlays.md), [NoiseLayer](NoiseLayer.md), [OverlayDrawer](OverlayDrawer.md), [PowerLayer](PowerLayer.md), [RoutesLayer](RoutesLayer.md)

## Tested by

[test_overlays](test_overlays.md)
