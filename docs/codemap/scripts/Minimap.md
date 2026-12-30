# Minimap

`game/ui/hud/minimap.gd` · extends `PanelContainer`

The bottom-left minimap: the world's own rendered texture (GpuWorld.texture) scaled down, so it shows exactly what the player knows: fog hides what it hides on the map, enemies show only where they are seen. Over it, the active map overlay's field (MapOverlays), then the camera's view as a frame and the threats with a position (alerts with an arrow) as dots. Click or drag on it to look there.

## Signals

- `navigate_requested(at: Vector2)`: The player clicked or dragged on the map: look at *at* (a world position).

## Properties

- `@onready picture: TextureRect = %Picture`
- `@onready field_layer: Control = %Field`
- `@onready marks_layer: Control = %Marks`

## Constants

- `FRONT_SIZE: float = 9.0`: How long a front's arrowhead is, in the picture's pixels.

Also: `VIEW_COLOR: Color = Color(1.0, 1.0, 1.0, 0.85)`, `THREAT_RADIUS: float = 3.0`

## Methods

- `setup(texture: Texture2D, world_size: int) -> void`: Hands down the world's texture and size (world pixels on a side).
- `show_view(view: Rect2) -> void`: The camera's view, in world pixels.
- `show_threats(alerts: Array[AlertBoard.Alert]) -> void`: Threat alerts (AlertBoard.Alert with arrow set and a position) as dots.
- `show_fronts(places: Array[Vector2]) -> void`: The fronts on the map's edge enemies come from: arrowheads pointing at the core, all run long.
- `show_field(texture: Texture2D, cell: float, tint: Color) -> void`: The active overlay's field picture (null for none): *cell* world pixels a texel, from the world's top left, drawn with *tint*. Updates to the texture show by themselves.
- `hide_undiscovered(memory: Texture2D) -> void`: Hides the overlay's field on ground never seen, by *memory* (GpuWorld.memory_texture); null shows it everywhere.
- `to_map(world: Vector2) -> Vector2`: World position -> the picture's pixels, and back.
- `to_world(map: Vector2) -> Vector2`

## Private methods

`_ready`, `_fit_field_material`, `_draw_field`, `_draw_marks`, `_on_picture_input`

## In scenes and resources

- `game/ui/hud/minimap.tscn` node `.` (PanelContainer)

## Uses

[AlertBoard](AlertBoard.md), [AlertStrip](AlertStrip.md), [MapOverlays](MapOverlays.md)

## Used by

[FloatingHud](FloatingHud.md), [Hud](Hud.md)

## Tested by

[test_phase5](test_phase5.md)
