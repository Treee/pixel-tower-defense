# SelectionSummary

`game/selection_summary.gd` · extends `RefCounted`

What a selection of several buildings adds up to, from their BuildingInfo snapshots: how many of each kind and how many are in each kind of trouble. The inspector's group view shows it.

## Properties

- `total: int = 0`
- `kinds: Dictionary[int, int] = {}`: BuildingCatalog kind -> how many are selected, in catalog order.
- `blueprints: int = 0`
- `ruins: int = 0`
- `damaged: int = 0`
- `low_ammo: int = 0`
- `dark: int = 0`
- `disconnected: int = 0`
- `dps: float = 0.0`

## Methods

- `static of(infos: Array[BuildingInfo]) -> SelectionSummary`
- `problems() -> PackedStringArray`: The trouble in the selection, as short phrases ("2 blueprints", "1 low on ammo").

## Uses

[BuildingInfo](BuildingInfo.md)

## Used by

[Inspector](Inspector.md), [InspectorText](InspectorText.md)

## Tested by

[test_inspector](test_inspector.md)
