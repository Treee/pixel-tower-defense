# StatList

`game/ui/hud/stat_list.gd` · extends `GridContainer`

Label/value pairs in two columns (the inspector's stats). Reuses its labels, so updating it every frame creates no nodes.

## Methods

- `show_rows(rows: Array[PackedStringArray]) -> void`

## In scenes and resources

- `game/ui/hud/inspector.tscn` node `Rows/Stats` (GridContainer)

## Used by

[Inspector](Inspector.md)
