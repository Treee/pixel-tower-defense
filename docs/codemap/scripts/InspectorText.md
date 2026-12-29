# InspectorText

`game/ui/inspector_text.gd` · extends `RefCounted`

The words the inspector and the cursor tooltips show, made from BuildingInfo snapshots, SelectionSummary and BuildController.placement_preview. Static and free of nodes, so it is unit tested; the scenes only lay the results out.

## Constants

- `WAKES_DEN: String = "Wakes a sleeping den"`: Placement tooltip warning: the building would stand inside a sleeping den's wake radius.

## Methods

- `static num(value: float) -> String`: One decimal at most: 2, 2.5.
- `static percent(share: float) -> String`
- `static stats(info: BuildingInfo) -> Array[PackedStringArray]`: Label/value pairs for the inspector's stat list, by what the building can do.
- `static meters(info: BuildingInfo) -> Array[Array]`: The meter rows a building shows: [label, value, maximum, text]. Health only when damaged, ammo only for turrets, build progress only while not built.
- `static hover_lines(info: BuildingInfo) -> PackedStringArray`: The hover tooltip's body: a few quick facts, no controls.
- `static group_lines(summary: SelectionSummary) -> PackedStringArray`: The group view's lines for a selection: total and trouble.
- `static placement(preview: Dictionary) -> Array`: The placement tooltip: [title, lines, severity, plain], severity as BuildingInfo.Severity; the first plain lines are facts (cost), the rest are the warnings or refusals the severity is about. See BuildController.placement_preview.

## Private methods

`_bonus`, `_move_placement`

## Uses

[BuildingCatalog](BuildingCatalog.md), [BuildingInfo](BuildingInfo.md), [SelectionSummary](SelectionSummary.md), [VentSpot](VentSpot.md)

## Used by

[CursorTooltip](CursorTooltip.md), [Inspector](Inspector.md), [WaveTile](WaveTile.md)

## Tested by

[test_extractor](test_extractor.md), [test_inspector](test_inspector.md)
