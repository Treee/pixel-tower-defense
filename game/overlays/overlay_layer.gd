class_name OverlayLayer
extends RefCounted
## One map overlay (DESIGN.md "Overlays", user 2026-12-23): a data source and how it is drawn.
## A **field** is a picture with one pixel per cell (field() returns it, MapOverlays stretches it
## over the world); **marks** are drawn straight onto the overlay node (draw_marks: circles,
## lines, arrows). A layer can do both. Subclasses fill in the parts they use; MapOverlays shows
## the active one and the overlay drawer lists them with their legend.

## Short unique name, kept in the preferences.
var id: StringName = &""
## The name in the overlay drawer.
var title: String = ""
## One line under the legend: what the layer shows.
var hint: String = ""
## Developer layers show only with Main.dev_tools(), in their own section of the drawer.
var dev: bool = false
## World pixels per field pixel (each side); 0 for a layer without a field.
var cell: float = 0.0
## How often (real seconds) the field is read again and the marks redrawn while the layer is
## shown.
var refresh_seconds: float = 1.0
## Multiplied over the field picture (its alpha too).
var tint: Color = Color.WHITE
## Marks that move by themselves (a flash, flow): redrawn every frame while shown.
var animated: bool = false
## The legend for a field: low to high along this gradient, labelled by legend_low and
## legend_high. Null: no ramp.
var ramp: Gradient
var legend_low: String = ""
var legend_high: String = ""
## The legend for marks: one row per color, [{color: Color, text: String}].
var keys: Array[Dictionary] = []


## The field as a picture (one pixel per cell, from the world's top left), or null when the
## layer has none or it hasn't changed since the last call.
func field() -> Image:
	return null


## Draws the layer's marks onto [param canvas] (world pixels).
func draw_marks(_canvas: CanvasItem) -> void:
	pass


## Called when the layer is shown (on true) or hidden (on false).
func shown(_on: bool) -> void:
	pass
