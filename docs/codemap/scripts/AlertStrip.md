# AlertStrip

`game/ui/hud/alert_strip.gd` · extends `VBoxContainer`

Icon-only alerts under the core and resources (AlertBoard decides what is shown). Each icon is tinted by urgency and shows a count; hover for the details, click for a list of what it covers with Locate buttons (the camera moves only when you press one). Closes its list on Esc (through Hud) or when the alert clears.

## Signals

- `locate_requested(at: Vector2)`: The player asked to look at *at* (a world position).

## Properties

- `@onready icons: HBoxContainer = %Icons`
- `@onready list_panel: PanelContainer = %ListPanel`
- `@onready list_title: Label = %ListTitle`
- `@onready list_close: Button = %ListClose`
- `@onready list_scroll: ScrollContainer = %ListScroll`
- `@onready list: VBoxContainer = %List`

## Constants

- `TOOLTIP_ENTRIES: int = 5`: Entries listed in an icon's tooltip; the list shows all that are kept.

Also: `SEVERITY_TOKENS: Array[StringName] = [&"secondary_text", &"warning", &"danger"]`, `LIST_HEIGHT: float = 220.0`

## Methods

- `show_alerts(alerts: Array[AlertBoard.Alert]) -> void`
- `close_list() -> bool`: Closes the list; false if it wasn't open.

## Private methods

`_ready`, `_build_icons`, `_tooltip`, `_toggle`, `_show_list`

## In scenes and resources

- `game/ui/hud/alert_strip.tscn` node `.` (VBoxContainer)

## Uses

[AlertBoard](AlertBoard.md), [UiIcons](UiIcons.md)

## Used by

[ExceptionOverlay](ExceptionOverlay.md), [FloatingHud](FloatingHud.md), [Hud](Hud.md), [Minimap](Minimap.md)
