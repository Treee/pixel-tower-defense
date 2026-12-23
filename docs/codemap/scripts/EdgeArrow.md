# EdgeArrow

`game/ui/hud/edge_arrow.gd` · extends `Control`

A clickable arrow at the screen's edge pointing at something off screen (the core under attack, a den that woke): an icon in a disc with a pointer toward the target. Click to look there. ExceptionOverlay places and reuses them.

## Signals

- `pressed(at: Vector2)`: The player clicked it: look at *at* (a world position).

## Properties

- `target: Vector2 = Vector2.ZERO`
- `direction: float = 0.0`
- `color: Color = Color.WHITE`
- `icon: Texture2D`

## Constants

`RADIUS: float = 11.0`

## Methods

- `_init() -> void`

## Private methods

`_draw`, `_gui_input`

## Used by

[ExceptionOverlay](ExceptionOverlay.md)
