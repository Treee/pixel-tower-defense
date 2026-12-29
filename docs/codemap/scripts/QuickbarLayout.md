# QuickbarLayout

`game/ui/quickbar_layout.gd` · extends `RefCounted`

Which tool sits in each quickbar slot: ROWS rows of ROW_SIZE slots, one of them active (the number keys pick its slots). Row 1 starts with the first tools in key order, row 2 with those that don't fit there; the empty slots are for the player's own choices. Kept by tool name (Preferences.quickbar), like pins, so tools added or reordered later don't scramble a player's layout. Pure data, unit tested.

## Properties

- `rows: Array[PackedInt32Array] = []`: Per row, a tool id per slot (EMPTY for none).
- `active_row: int = 0`

## Constants

- `RENAMED: Dictionary[String, String]`: Turret names saved before the roster rename (2026-12-21), so old quickbars still load.

Also: `ROWS: int = 2`, `ROW_SIZE: int = 10`, `EMPTY: int = BuildController.TOOL_NONE`

## Methods

- `_init() -> void`
- `reset() -> void`: Back to the default: the tools in key order, row after row, then empty slots.
- `tool_at(row: int, index: int) -> int`
- `active_tools() -> Array[int]`: The active row's tools, slot by slot (what the number keys pick).
- `set_tool(row: int, index: int, tool: int) -> void`: Puts *tool* in a slot (EMPTY clears it).
- `swap(from_row: int, from_index: int, to_row: int, to_index: int) -> void`: Swaps two slots' tools (dragging one slot onto another, in any row).
- `next_row() -> void`
- `to_names() -> Array[PackedStringArray]`: The layout as tool names per row ("" for an empty slot), for Preferences.
- `from_names(saved: Array) -> void`: Takes a saved layout (`to_names()`); unknown names become empty slots, missing rows and slots keep their defaults. Nothing saved: the default stays.
- `static tool_of(tool_name: String) -> int`: The tool named *tool_name* (or once named so: RENAMED), or EMPTY.

## Uses

[BuildController](BuildController.md), [UiContent](UiContent.md)

## Used by

[Quickbar](Quickbar.md), [QuickbarSlot](QuickbarSlot.md)

## Tested by

[test_floating_hud](test_floating_hud.md), [test_phase5](test_phase5.md), [test_upgrades](test_upgrades.md)
