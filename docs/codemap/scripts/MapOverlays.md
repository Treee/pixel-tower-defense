# MapOverlays

`game/overlays/map_overlays.gd` · extends `Node2D`

The map overlays (DESIGN.md "Overlays", user 2026-12-23): holds every OverlayLayer and shows one at a time over the world, its field stretched over the map by the Field sprite and its marks drawn by this node. Which one shows: the layer the picked tool brings (a turret tool brings Firepower) while there is one, else the layer chosen by hand. Refreshes in real time, so a paused game still shows what it holds. Main adds the layers and wires the drawer.

## Signals

- `active_changed(id: StringName, chosen: StringName)`: The shown layer changed: *id* ("" for none); *chosen* is the one picked by hand.
- `field_changed(texture: Texture2D, cell: float, tint: Color)`: The shown field picture changed: *texture* (null for none) covers *cell* world pixels a texel, drawn with *tint*. The texture is updated in place as the field is read again, so this fires only when it is swapped (for the minimap).

## Properties

- `@onready field_sprite: Sprite2D = $Field`

## Constants

`KNOWN_GROUND: Shader`

## Methods

- `add_layer(overlay: OverlayLayer) -> void`
- `static known_ground_material(memory: Texture2D, map_per_unit: Vector2) -> ShaderMaterial`: A material that shows a CanvasItem only over ground seen at some point: *memory* is GpuWorld.memory_texture, *map_per_unit* the share of the map one unit of the item's own coordinates covers.
- `hide_undiscovered(memory: Texture2D, world_size: int) -> void`: Hides fields and marks on ground never seen (undiscovered ground is black), by *memory* (GpuWorld.memory_texture) of a *world_size* map; null shows them everywhere.
- `set_palette(palette: OverlayPalette) -> void`: Gives every layer the colors of *palette* and redraws the shown one; active_changed fires again, so the legend follows.
- `layers(dev: bool) -> Array[OverlayLayer]`: The layers for the drawer: player layers, and developer ones too with *dev*.
- `layer(id: StringName) -> OverlayLayer`
- `active_layer() -> OverlayLayer`: The layer shown now, or null.
- `chosen() -> StringName`
- `set_chosen(id: StringName) -> void`: The layer picked by hand ("" for none); unknown ids count as none.
- `set_tool_layer(id: StringName) -> void`: The layer the picked tool brings ("" when it brings none); it shows over the chosen one.
- `refresh() -> void`: Reads the active layer's field again and redraws its marks now. A layer that builds its field on a worker thread shows it a few frames later (take_built).
- `take_built() -> void`: Shows the picture a worker finished for the active layer, if there is one.

## Private methods

`_ready`, `_fit_field_material`, `_apply`, `_process`, `_show_field`, `_draw`

## In scenes and resources

- `game/overlays/map_overlays.tscn` node `.` (Node2D)

## Shaders

`game/overlays/known_ground.gdshader`

## Uses

[FrameCosts](FrameCosts.md), [OverlayLayer](OverlayLayer.md), [OverlayPalette](OverlayPalette.md)

## Used by

[Main](Main.md), [Minimap](Minimap.md)

## Tested by

[test_overlays](test_overlays.md)
