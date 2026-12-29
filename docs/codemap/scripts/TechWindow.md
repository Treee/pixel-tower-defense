# TechWindow

`game/ui/tech_window.gd` · extends `Control`

The centered tech tree window (T, the points under the kill count, or the game-over panel): what tech points can buy for every run from now on. One TechRow per TechCatalog track. The game keeps running behind it. Buying sends buy_pressed; levels and points come from LifetimeProgress.

## Signals

- `buy_pressed(track: TechCatalog.Track)`

## Properties

- `@onready close_button: Button = %CloseButton`
- `@onready points_icon: TextureRect = %PointsIcon`
- `@onready points_label: Label = %PointsLabel`
- `@onready track_rows: VBoxContainer = %TrackRows`

## Constants

`ROW_SCENE: PackedScene = preload("res://game/ui/tech_row.tscn")`

## Methods

- `setup(lifetime: LifetimeProgress) -> void`: Hands down where levels and points are read from. Without it (tests, tools) it never opens.
- `toggle() -> void`
- `open() -> void`
- `close() -> void`

## Private methods

`_ready`, `_refresh`

## In scenes and resources

- `game/ui/tech_window.tscn` node `.` (Control)

## Uses

[LifetimeProgress](LifetimeProgress.md), [TechCatalog](TechCatalog.md), [TechRow](TechRow.md), [UiContent](UiContent.md), [UiIcons](UiIcons.md)

## Used by

[Hud](Hud.md)

## Tested by

[test_tech_tree](test_tech_tree.md)
