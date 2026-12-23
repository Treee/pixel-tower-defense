# WaveTile

`game/ui/hud/wave_tile.gd` · extends `PanelContainer`

One wave in the wave strip, on one line: its number, then its enemies as up to two thumbnails (the biggest groups) and "×count" for the whole wave, or the boss and "Boss" on a boss wave. Tiles sit edge to edge in one bar: past waves are shaded, the current wave is outlined. Hover a thumbnail for the variant, the tile for the wave's totals, or for a finished wave what actually happened. Fixed width, so browsing never shifts the row.

## Properties

- `state: State = State.EMPTY`
- `@onready number_label: Label = %NumberLabel`
- `@onready thumbs: HBoxContainer = %Thumbs`

## Constants

- `PAD_Y: float = 2.0`: Vertical padding inside a tile, kept small so the strip stays low.
- `THUMB_BOX: int = 9`: Thumbnails fit bodies up to this size; bigger ones (bosses) are drawn at this size.

Also: `STATE_NAMES: Array[String]`, `WIDTH: float = 88.0`, `SHOWN: int = 2`

## Enums

- `State { EMPTY, DONE, ACTIVE, NEXT, PROVISIONAL, UNKNOWN }`

## Methods

- `show_wave(number: int, tile_state: State, plan: WavePlan, record: WaveLog.Record, salvage_share: float, current: bool = false) -> void`: Shows wave *number* in *state* from *plan* (null when unknown); *record* is its log for a finished wave. *salvage_share*: debris efficiency. *current*: the wave being fought, or the next one during a break (outlined).
- `static shown_order(variants: Array[EnemyVariant]) -> Array[EnemyVariant]`: The variants in the order the tile shows them: the boss first, then by count, largest first.
- `static details(plan: WavePlan, record: WaveLog.Record, tile_state: State, salvage_share: float) -> String`: The tile's tooltip: the wave's totals, where it comes from, every enemy group (count, kind, level, element and affixes, HP each), what it can cost and drop; for a finished wave what happened; provisional waves say what may still change.

## Private methods

`_ready`, `_paint`, `_caption`, `_thumbnail`

## In scenes and resources

- `game/ui/hud/wave_tile.tscn` node `.` (PanelContainer)

## Uses

[EnemyVariant](EnemyVariant.md), [InspectorText](InspectorText.md), [UiIcons](UiIcons.md), [WaveLog](WaveLog.md), [WavePlan](WavePlan.md)

## Used by

[WaveCarousel](WaveCarousel.md)

## Tested by

[test_alerts](test_alerts.md)
