# ManagementGrid

`game/ui/hud/management_grid.gd` · extends `PanelContainer`

The bottom-right 3×2 grid of buttons that open the management windows: Build (catalog), Blueprints, Upgrades / Statistics, Resources, Overlays. A button stays pressed while its window is open. Small badges give live status without changing a button's size: how many upgrades can be bought now, and a dot when a store is nearly full (amber) or losing income (red). Blueprints is a placeholder until it is built.

## Signals

- `build_pressed`
- `upgrades_pressed`
- `resources_pressed`
- `statistics_pressed`
- `overlays_pressed`

## Properties

- `@onready build_button: Button = %BuildButton`
- `@onready blueprints_button: Button = %BlueprintsButton`
- `@onready upgrades_button: Button = %UpgradesButton`
- `@onready statistics_button: Button = %StatisticsButton`
- `@onready resources_button: Button = %ResourcesButton`
- `@onready overlays_button: Button = %OverlaysButton`
- `@onready upgrades_badge: Label = %UpgradesBadge`
- `@onready resources_dot: ColorRect = %ResourcesDot`

## Methods

- `show_open(build: bool, upgrades: bool, resources: bool, statistics: bool = false, overlays: bool = false) -> void`: Keeps each button pressed while its window is open.
- `show_affordable_upgrades(count: int) -> void`
- `show_storage_pressure(nearly_full: bool, losing: bool) -> void`: *nearly_full*: a store that loses income past its cap is nearly full; *losing*: income is being lost at a cap now.

## Private methods

`_ready`

## In scenes and resources

- `game/ui/hud/management_grid.tscn` node `.` (PanelContainer)

## Uses

[UiIcons](UiIcons.md)

## Used by

[FloatingHud](FloatingHud.md), [Hud](Hud.md)
