# StatisticsWindow

`game/ui/statistics_window.gd` · extends `Control`

The centered statistics window (I): measured numbers only, in three tabs. Waves: what each wave brought, cost and earned (the wave log). Economy: every resource's income and uses per source right now (the same flows as the resource tooltips). Network: buildings, build power, packets, queues and the busiest links. Refreshed once a second while open; the game keeps running.

## Properties

- `@onready close_button: Button = %CloseButton`
- `@onready wave_table: GridContainer = %WaveTable`
- `@onready economy_table: GridContainer = %EconomyTable`
- `@onready network_table: GridContainer = %NetworkTable`

## Constants

`REFRESH_SECONDS: float = 1.0`, `WAVES_SHOWN: int = 40`, `FONT_SIZE: int = 12`

## Methods

- `setup(wave_log: WaveLog, buildings: Buildings, resources: Dictionary[int, Array]) -> void`: Hands down where the numbers come from. *resources*: Hud's latest values per resource ([amount, cap, sources, net, trend, limits]), kept by reference.
- `toggle() -> void`
- `open() -> void`
- `close() -> void`
- `refresh() -> void`

## Private methods

`_ready`, `_process`, `_fill`

## In scenes and resources

- `game/ui/statistics_window.tscn` node `.` (Control)

## Uses

[Buildings](Buildings.md), [StatisticsText](StatisticsText.md), [UiContent](UiContent.md), [UiIcons](UiIcons.md), [WaveLog](WaveLog.md)

## Used by

[Hud](Hud.md)
