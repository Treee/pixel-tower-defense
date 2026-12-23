# Quickbar

`game/ui/hud/quickbar.gd` · extends `PanelContainer`

The bottom-center tool bar: QuickbarLayout.ROWS rows of slots (row 1 at the bottom), one row active: the number keys pick its slots and only it shows key labels. Tab or a row's number button switches rows. Tools are assigned by dragging them onto a slot (from the build catalog or another slot, which swaps them) and cleared by right click; the layout is kept in Preferences by Hud. Shows prices, locks and which tool is selected; reports with signals.

## Signals

- `tool_selected(tool_id: int)`: The player clicked a slot holding *tool_id*.
- `layout_changed(tools: Array[int])`: The active row or its tools changed: *tools* per slot, for the number keys.
- `edited`: The player changed which tools sit where (to be saved).

## Properties

- `layout: QuickbarLayout = QuickbarLayout.new()`
- `@onready rows: VBoxContainer = %Rows`

## Constants

`SLOT_SCENE: PackedScene = preload("res://game/ui/hud/quickbar_slot.tscn")`

## Methods

- `load_names(saved: Array) -> void`: Takes a saved layout (Preferences.quickbar; empty keeps the default).
- `names() -> Array[PackedStringArray]`: The layout by tool names, for Preferences.
- `reset_layout() -> void`: Back to the default layout.
- `next_row() -> void`
- `set_active_row(row: int) -> void`
- `active_tools() -> Array[int]`: The active row's tools, slot by slot.
- `slot_at(row: int, index: int) -> QuickbarSlot`
- `set_tool_locked(kind: int, locked: bool) -> void`: Greys out the slots of building *kind* while it is locked.
- `show_tool_cost(kind: int, rubble: int) -> void`: What placing a *kind* costs now in rubble (a generator's price rises).
- `set_budget(rubble: int) -> void`: The rubble on hand, for coloring prices.
- `select_tool(tool_id: int) -> void`: Shows *tool_id* as selected (also when it was chosen by key); TOOL_NONE clears it.

## Private methods

`_ready`, `_on_slot_pressed`, `_on_dropped`, `_on_cleared`, `_changed`, `_refresh`

## In scenes and resources

- `game/ui/hud/quickbar.tscn` node `.` (PanelContainer)

## Uses

[BuildController](BuildController.md), [BuildingCatalog](BuildingCatalog.md), [QuickbarLayout](QuickbarLayout.md), [QuickbarSlot](QuickbarSlot.md), [UiContent](UiContent.md)

## Used by

[FloatingHud](FloatingHud.md), [Hud](Hud.md)

## Tested by

[test_floating_hud](test_floating_hud.md), [test_phase5](test_phase5.md)
