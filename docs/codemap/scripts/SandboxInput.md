# SandboxInput

`game/tools/sandbox_input.gd` · extends `Node`

World clicks for the debug sandbox tools: painting materials (map builder), spawning enemies where the player clicks and placing spawn points (spawn controller). Sits after BuildController in the tree, so it sees mouse input first (unhandled input runs from the last child up) and takes it while a tool is on. Only signals; main applies the paint and the spawns.

## Signals

- `painted(cell: Vector2i, radius: int, material: int)`: Paint *material* (PixelMaterial id, plus pile units × 256 and the force bit) in a circle of *radius* cells around *cell*.
- `spawn_clicked(at: Vector2)`: The player clicked *at* (world position) while click-to-spawn is on.
- `point_clicked(at: Vector2, add: bool)`: The player left-clicked (*add* true) or right-clicked *at* while placing spawn points: add a point there, or remove the nearest.

## Properties

- `tool: Tool = Tool.NONE`
- `paint_material: int = PixelMaterial.BEDROCK`: Material for the left button; the right button paints `erase_material`.
- `erase_material: int = PixelMaterial.EMPTY`
- `radius: int = 3`

## Enums

- `Tool { NONE, PAINT, SPAWN, POINTS }`

## Private methods

`_unhandled_input`, `_paint_to`, `_world_position`

## In scenes and resources

- `game/main.tscn` node `SandboxInput` (Node)

## Uses

[PixelMaterial](PixelMaterial.md)

## Used by

[Main](Main.md)
