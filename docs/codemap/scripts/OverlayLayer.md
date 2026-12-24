# OverlayLayer

`game/overlays/overlay_layer.gd` · extends `RefCounted`

One map overlay (DESIGN.md "Overlays", user 2026-12-23): a data source and how it is drawn. A **field** is a picture with one pixel per cell (field() returns it, MapOverlays stretches it over the world); **marks** are drawn straight onto the overlay node (draw_marks: circles, lines, arrows). A layer can do both. Subclasses fill in the parts they use; MapOverlays shows the active one and the overlay drawer lists them with their legend.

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
- `keys: Array[Dictionary] = []`: The legend for marks: one row per color, [{color: Color, text: String}].

## Methods

- `field() -> Image`: The field as a picture (one pixel per cell, from the world's top left), or null when the layer has none or it hasn't changed since the last call.
- `draw_marks(_canvas: CanvasItem) -> void`: Draws the layer's marks onto *canvas* (world pixels).
- `shown(_on: bool) -> void`: Called when the layer is shown (on true) or hidden (on false).

## Used by

[BotLayer](BotLayer.md), [FirepowerLayer](FirepowerLayer.md), [Hud](Hud.md), [Main](Main.md), [MapOverlays](MapOverlays.md), [NoiseLayer](NoiseLayer.md), [OverlayDrawer](OverlayDrawer.md), [PowerLayer](PowerLayer.md)
