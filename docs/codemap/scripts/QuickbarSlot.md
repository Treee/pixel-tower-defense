# QuickbarSlot

`game/ui/hud/quickbar_slot.gd` · extends `Button`

One quickbar slot: a tool's icon with its key in the corner and its rubble price below, or empty. Pressed (amber) while its tool is selected; greyed out while locked; the price turns red when the rubble isn't there. Drag a tool onto it (from the build catalog or another slot) to assign it; right click clears it. The Quickbar applies the change.

## Signals

- `dropped(row: int, index: int, data: Dictionary)`: A tool was dropped here: *data* holds "quickbar_tool", and "row" and "index" when it came from another slot (then the two swap).
- `cleared(row: int, index: int)`: The player right-clicked this slot to empty it.

## Properties

- `tool_id: int = QuickbarLayout.EMPTY`
- `row: int = 0`
- `index: int = 0`
- `price: int = 0`
- `locked: bool = false`
- `@onready picture: TextureRect = %Picture`
- `@onready key_label: Label = %KeyLabel`
- `@onready price_label: Label = %PriceLabel`

## Constants

- `DRAG_KEY: String = "quickbar_tool"`: A drag's data carries this key (see BuildCatalog and _get_drag_data).

Also: `EMPTY_TEXT: String`

## Methods

- `setup(id: int, key_text: String) -> void`: Shows *id* (or QuickbarLayout.EMPTY) with *key_text* in the corner.
- `set_price(rubble: int) -> void`
- `set_locked(on: bool) -> void`
- `set_budget(rubble: int) -> void`: Colors the price by whether *rubble* covers it.

## Private methods

`_refresh_tooltip`, `_get_drag_data`, `_can_drop_data`, `_drop_data`, `_gui_input`

## In scenes and resources

- `game/ui/hud/quickbar_slot.tscn` node `.` (Button)

## Uses

[QuickbarLayout](QuickbarLayout.md), [UiContent](UiContent.md)

## Used by

[BuildCatalog](BuildCatalog.md), [Quickbar](Quickbar.md)

## Tested by

[test_floating_hud](test_floating_hud.md), [test_phase5](test_phase5.md)
