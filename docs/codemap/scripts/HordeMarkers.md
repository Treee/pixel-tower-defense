# HordeMarkers

`prototype/horde/horde_markers.gd` · extends `Node2D`

Draws what the field texture doesn't: flamethrowers (body, HP bar), spawn points and the brush circle under the cursor. World coordinates are sim pixels.

## Properties

- `flamers: PackedVector4Array = PackedVector4Array()`
- `flamer_hp: float = 100.0`
- `sources: PackedVector2Array = PackedVector2Array()`
- `brush_at: Vector2 = Vector2.ZERO`
- `brush_radius: float = 8.0`

## Constants

`FLAMER_COLOR: Color = Color(1.0, 0.55, 0.15)`, `SOURCE_COLOR: Color = Color(0.8, 0.2, 0.6, 0.6)`, `BRUSH_COLOR: Color = Color(1.0, 1.0, 1.0, 0.35)`

## Private methods

`_draw`

## In scenes and resources

- `prototype/horde/horde_prototype.tscn` node `Markers` (Node2D)
- `prototype/pixel_horde/pixel_horde_prototype.tscn` node `Markers` (Node2D)

## Used by

[horde_prototype](horde_prototype.md), [pixel_horde_prototype](pixel_horde_prototype.md)
