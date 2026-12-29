# TechRow

`game/ui/tech_row.gd` · extends `HBoxContainer`

One track in the tech window: name and what it does, level, effect now → next, and a buy button with the price in tech points.

## Signals

- `buy_pressed(track: TechCatalog.Track)`

## Properties

- `track: TechCatalog.Track = TechCatalog.Track.DAMAGE`
- `@onready name_label: Label = %NameLabel`
- `@onready description_label: Label = %DescriptionLabel`
- `@onready level_label: Label = %LevelLabel`
- `@onready effect_label: Label = %EffectLabel`
- `@onready buy_button: Button = %BuyButton`

## Methods

- `setup(track_id: TechCatalog.Track) -> void`
- `show_state(level: int, points: int) -> void`: The track at *level* with *points* tech points to spend.

## In scenes and resources

- `game/ui/tech_row.tscn` node `.` (HBoxContainer)

## Uses

[TechCatalog](TechCatalog.md), [UiContent](UiContent.md), [UiIcons](UiIcons.md)

## Used by

[TechWindow](TechWindow.md)

## Tested by

[test_tech_tree](test_tech_tree.md)
