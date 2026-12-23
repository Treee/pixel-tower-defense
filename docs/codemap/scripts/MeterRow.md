# MeterRow

`game/ui/hud/meter_row.gd` · extends `HBoxContainer`

One labelled bar in the inspector: health, ammo, build progress, a store, XP.

## Properties

- `@onready name_label: Label = %NameLabel`
- `@onready bar: ProgressBar = %Bar`
- `@onready value_label: Label = %ValueLabel`

## Methods

- `show_meter(label: String, value: float, maximum: float, text: String) -> void`

## In scenes and resources

- `game/ui/hud/meter_row.tscn` node `.` (HBoxContainer)

## Used by

[EnemyCard](EnemyCard.md), [Inspector](Inspector.md)
