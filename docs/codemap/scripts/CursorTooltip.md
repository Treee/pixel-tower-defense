# CursorTooltip

`game/ui/hud/cursor_tooltip.gd` · extends `PanelContainer`

A small panel next to the mouse: what a hovered building is doing (no controls), or what placing or relocating right now would cost and why spots are refused. Sits below and right of the cursor, flips to the other side near the screen's edges and never leaves the screen. Shown only while the inspect action (right mouse button) is held, so it never covers the view otherwise; a shorter press is a click (BuildController.INSPECT_HOLD_MSEC). Hud feeds it; the placement text wins over the hover. Under it, one line from the shown map overlay (OverlayLayer.value_at), when there is one.

## Properties

- `@onready icon: TextureRect = %Icon`
- `@onready title_label: Label = %TitleLabel`
- `@onready status_label: Label = %StatusLabel`
- `@onready body_label: Label = %BodyLabel`
- `@onready overlay_label: Label = %OverlayLabel`

## Constants

- `OFFSET: Vector2 = Vector2(18, 18)`: Gap between the cursor and the panel, in HUD pixels.

Also: `MARGIN: float = 4.0`

## Methods

- `setup(buildings: Buildings) -> void`
- `show_hover(slot: int) -> void`
- `show_placement(preview: Dictionary) -> void`
- `show_world(text: Dictionary, world_icon: Texture2D) -> void`: Shows *text* (a WorldText dictionary) when no building is hovered and nothing is being placed; an empty one hides it.
- `show_overlay_value(text: String) -> void`: The shown overlay's line for the spot under the cursor ("" for none), added under whatever the tooltip shows.

## Private methods

`_ready`, `_input`, `_notification`, `_let_go`, `_process`, `_show_building`, `_show_placement`, `_show_overlay`, `_show_status`, `_show_body`, `_follow_mouse`

## In scenes and resources

- `game/ui/hud/cursor_tooltip.tscn` node `.` (PanelContainer)

## Uses

[BuildController](BuildController.md), [BuildingInfo](BuildingInfo.md), [BuildingLayout](BuildingLayout.md), [Buildings](Buildings.md), [InspectorText](InspectorText.md), [UiIcons](UiIcons.md)

## Used by

[FloatingHud](FloatingHud.md), [Hud](Hud.md)

## Tested by

[test_inspect_hold](test_inspect_hold.md)
