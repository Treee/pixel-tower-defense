# UpgradeRow

`game/ui/hud/upgrade_row.gd` · extends `HBoxContainer`

One upgrade track in the upgrades drawer: name, level, effect now → next, and a buy button with the price in its currency. When it can't be bought the button says why (short of the currency, needs storage, locked, maxed).

## Signals

- `buy_pressed(track: int)`

## Properties

- `track: int = -1`
- `@onready name_label: Label = %NameLabel`
- `@onready level_label: Label = %LevelLabel`
- `@onready effect_label: Label = %EffectLabel`
- `@onready buy_button: Button = %BuyButton`

## Methods

- `setup(track_id: int) -> void`
- `show_state(level: int, cost: int, state: UpgradeDrawer.State) -> void`

## In scenes and resources

- `game/ui/hud/upgrade_row.tscn` node `.` (HBoxContainer)

## Uses

[BuildingCatalog](BuildingCatalog.md), [UiContent](UiContent.md), [UpgradeCatalog](UpgradeCatalog.md), [UpgradeDrawer](UpgradeDrawer.md)

## Used by

[UpgradeDrawer](UpgradeDrawer.md)

## Tested by

[test_management](test_management.md)
