# BuildCatalog

`game/ui/build_catalog.gd` · extends `Control`

The centered build catalog: every building and tool as a tile, filtered by category and a search, built from the content list (new buildings show up without scene edits). Clicking a tile picks that tool and closes the window; dragging one onto a quickbar slot puts it there. Locked tiles say why; prices turn red when the rubble isn't there. Gameplay keeps running while it is open.

## Signals

- `tool_selected(tool_id: int)`

## Properties

- `@onready search: LineEdit = %Search`
- `@onready close_button: Button = %CloseButton`
- `@onready categories: VBoxContainer = %Categories`
- `@onready tiles: GridContainer = %Tiles`

## Constants

`ALL: String = "All"`, `TILE_SIZE: Vector2 = Vector2(96, 76)`

## Methods

- `toggle() -> void`
- `open() -> void`
- `close() -> void`
- `set_tool_locked(kind: int, locked: bool) -> void`
- `show_tool_cost(kind: int, rubble: int) -> void`
- `set_budget(rubble: int) -> void`

## Private methods

`_ready`, `_pick`, `_refresh_tile`, `_drag_tile`, `_apply_filter`

## In scenes and resources

- `game/ui/build_catalog.tscn` node `.` (Control)

## Uses

[BuildingCatalog](BuildingCatalog.md), [QuickbarSlot](QuickbarSlot.md), [UiContent](UiContent.md), [UiIcons](UiIcons.md)

## Used by

[Hud](Hud.md)

## Tested by

[test_management](test_management.md), [test_phase5](test_phase5.md)
