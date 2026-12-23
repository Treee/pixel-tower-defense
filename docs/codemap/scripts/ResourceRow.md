# ResourceRow

`game/ui/hud/resource_row.gd` · extends `HBoxContainer`

One resource in the resources drawer: a pin (show it in the HUD), icon, name, amount / cap, gauge and net rate. The gauge follows the same rules as the HUD's (ResourceGauge).

## Signals

- `pin_toggled(resource: int, on: bool)`

## Properties

- `resource: int = -1`
- `@onready pin_check: CheckBox = %PinCheck`
- `@onready gauge_row: ResourceGauge = %Gauge`
- `@onready name_label: Label = %NameLabel`
- `@onready cap_label: Label = %CapLabel`
- `@onready rate_label: Label = %RateLabel`

## Methods

- `setup(resource_id: int, pinned: bool) -> void`
- `show_pinned(pinned: bool) -> void`: Ticks the pin box without announcing it (the pins changed elsewhere).
- `show_amount(amount: int, cap: int, losing: bool, net: float, tooltip: String) -> void`

## In scenes and resources

- `game/ui/hud/resource_row.tscn` node `.` (HBoxContainer)

## Uses

[CoreResources](CoreResources.md), [ResourceGauge](ResourceGauge.md), [UiContent](UiContent.md)

## Used by

[ResourceDrawer](ResourceDrawer.md)
