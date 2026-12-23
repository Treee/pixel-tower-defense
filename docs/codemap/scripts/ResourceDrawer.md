# ResourceDrawer

`game/ui/hud/resource_drawer.gd` · extends `PanelContainer`

The resources drawer, opening upward above the management grid: every resource with its amount, cap, gauge and net rate, and a pin choosing whether the HUD shows it. Built from the content list (new resources show up without scene edits); a search narrows it once the list is long. Shows what Hud hands it; pins are saved in Preferences.

## Signals

- `pin_toggled(resource: int, on: bool)`

## Properties

- `@onready search: LineEdit = %Search`
- `@onready close_button: Button = %CloseButton`
- `@onready list: VBoxContainer = %List`

## Constants

- `SEARCH_FROM: int = 8`: The search field shows from this many resources on.

Also: `ROW_SCENE: PackedScene = preload("res://game/ui/hud/resource_row.tscn")`

## Methods

- `setup(pinned: Array[int]) -> void`: Builds a row per resource, pinned as *pinned* says.
- `show_pinned(pinned: Array[int]) -> void`: Brings the pin boxes in line with the pinned resources.
- `open() -> void`
- `close() -> void`
- `show_resource(resource: int, amount: int, cap: int, losing: bool, net: float, tooltip: String) -> void`: Shows one resource (only while open; the HUD sends this often).

## Private methods

`_ready`, `_apply_filter`

## In scenes and resources

- `game/ui/hud/resource_drawer.tscn` node `.` (PanelContainer)

## Uses

[ResourceRow](ResourceRow.md), [UiContent](UiContent.md), [UiIcons](UiIcons.md)

## Used by

[FloatingHud](FloatingHud.md), [Hud](Hud.md)
