# test_inspect_hold

`test/unit/test_inspect_hold.gd` · extends `GutTest`

Right click: held it shows the cursor tooltip, let go quickly it cancels.

## Constants

`TOOLTIP: PackedScene = preload("res://game/ui/hud/cursor_tooltip.tscn")`, `HOLD_SECONDS: float = BuildController.INSPECT_HOLD_MSEC / 1000.0 + 0.1`

## Methods

- `test_tooltip_is_hidden_without_the_button() -> void`
- `test_tooltip_shows_on_a_hold_and_hides_on_release() -> void`
- `test_tooltip_hides_when_the_window_loses_focus() -> void`
- `test_a_click_drops_the_tool_on_release() -> void`
- `test_a_hold_keeps_the_tool() -> void`
- `test_a_release_without_a_press_on_the_world_does_nothing() -> void`
- `test_escape_drops_the_tool_at_once() -> void`

## Private methods

`_right`, `_tooltip`, `_controller`

## Uses

[BuildController](BuildController.md), [BuildingInfo](BuildingInfo.md), [CursorTooltip](CursorTooltip.md)
