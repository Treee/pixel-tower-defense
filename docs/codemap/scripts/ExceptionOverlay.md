# ExceptionOverlay

`game/ui/hud/exception_overlay.gd` · extends `Control`

Screen-space markers over buildings in trouble (Buildings.problems), drawn by this one node (no node per building) at a fixed screen size, so they read at any zoom and under any lighting. Markers that would overlap merge into one with a count, showing the most urgent problem. Healthy buildings get nothing. Also places EdgeArrows for threats off screen. Sits under the HUD modules and ignores the mouse; only the arrows take clicks.

## Signals

- `locate_requested(at: Vector2)`: The player clicked an arrow: look at *at* (a world position).

## Properties

- `arrow_area: Rect2 = Rect2()`: Where arrows may go (this control's pixels): the screen less the HUD modules along its top and bottom, so no module covers them. Empty: the whole control.

## Constants

- `CLUSTER: float = 22.0`: Markers closer than this (HUD pixels) merge.
- `ARROW_INSET: float = 19.0`: Arrows sit this far in from the edge of arrow_area.

Also: `MARKER_RADIUS: float = 8.0`, `PROBLEM_TOKENS: Array[StringName]`

## Methods

- `show_problems(problems: Array[Dictionary]) -> void`
- `show_threats(alerts: Array[AlertBoard.Alert]) -> void`: Alerts that may need an arrow (those with arrow set and a position).
- `static clusters(points: PackedVector2Array, kinds: PackedInt32Array, cell: float) -> Array[Dictionary]`: Merges *points* (with their Buildings.Problem in *kinds*) that share a *cell*-sized square: [{at (the first point), problem (the most urgent), count}].
- `static edge_point(rect: Rect2, target: Vector2, inset: float) -> Vector2`: Where an arrow toward *target* sits on *rect*'s edge (both in the same pixels): on the line from the rect's middle to the target, *inset* inside the edge. Returns *target* itself when it is inside.

## Private methods

`_ready`, `_process`, `_to_local`, `_draw`, `_place_arrows`

## In scenes and resources

- `game/ui/hud/floating_hud.tscn` node `ExceptionOverlay` (Control)

## Uses

[AlertBoard](AlertBoard.md), [AlertStrip](AlertStrip.md), [BuildingLayout](BuildingLayout.md), [EdgeArrow](EdgeArrow.md), [UiIcons](UiIcons.md)

## Used by

[FloatingHud](FloatingHud.md), [Hud](Hud.md)

## Tested by

[test_alerts](test_alerts.md)
