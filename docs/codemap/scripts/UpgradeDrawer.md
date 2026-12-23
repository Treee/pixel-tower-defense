# UpgradeDrawer

`game/ui/hud/upgrade_drawer.gd` · extends `PanelContainer`

The upgrades drawer, opening upward above the management grid: every global upgrade track of this run, grouped by its catalog group (Logistics, Storage, ... then one group per turret with its unlock first), built from UpgradeCatalog so new tracks show up without scene edits. Search and a "can buy" filter narrow the list. Buying sends buy_pressed; the levels and prices come from RunState.

## Signals

- `buy_pressed(track: int)`
- `affordable_changed(count: int)`: How many tracks can be bought right now changed (for the grid's badge).

## Properties

- `@export list_height: float = 300.0`: Height of the scrolling list, in pixels.
- `@onready tabs: TabBar = %Tabs`
- `@onready search: LineEdit = %Search`
- `@onready affordable_check: CheckBox = %AffordableCheck`
- `@onready close_button: Button = %CloseButton`
- `@onready scroll: ScrollContainer = %Scroll`
- `@onready list: VBoxContainer = %List`

## Constants

`ROW_SCENE: PackedScene = preload("res://game/ui/hud/upgrade_row.tscn")`

## Enums

- `State { AVAILABLE, MAXED, LOCKED, NEEDS_STORAGE, SHORT }`: Why a track can or can't be bought, in the order they are checked.

## Methods

- `static state_of(run_state: RunState, track: int) -> State`: The state of *track* for *run_state*: what the buy button shows.
- `static grouped_tracks() -> Dictionary[String, Array]`: The tracks in list order, by group: economy groups as the catalog orders them, then a group per turret with its unlock first.
- `setup(run_state: RunState) -> void`: Hands down where levels and amounts are read from.
- `open() -> void`
- `close() -> void`

## Private methods

`_ready`, `_process`, `_apply_filter`, `_heading`

## In scenes and resources

- `game/ui/hud/upgrade_drawer.tscn` node `.` (PanelContainer)

## Uses

[RunState](RunState.md), [UiIcons](UiIcons.md), [UpgradeCatalog](UpgradeCatalog.md), [UpgradeRow](UpgradeRow.md)

## Used by

[FloatingHud](FloatingHud.md), [Hud](Hud.md), [UpgradeRow](UpgradeRow.md)

## Tested by

[test_management](test_management.md)
