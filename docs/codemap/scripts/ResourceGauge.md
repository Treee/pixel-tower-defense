# ResourceGauge

`game/ui/hud/resource_gauge.gd` · extends `HBoxContainer`

One resource in the HUD: icon, amount and a storage gauge. The gauge is the resource's color, amber when a store that loses income past its cap is nearly full, and red while income is actually being lost. Uncapped resources show no gauge. The tooltip carries the details (cap, rates, sources and limits).

## Properties

- `resource: int = -1`
- `@onready icon: TextureRect = %Icon`
- `@onready amount_label: Label = %AmountLabel`
- `@onready gauge: ProgressBar = %Gauge`

## Methods

- `setup(resource_id: int) -> void`: Shows *resource_id* (a ResourceCatalog id).
- `show_amount(amount: int, cap: int, losing: bool) -> void`: *losing*: income is being lost at the cap right now.

## In scenes and resources

- `game/ui/hud/resource_gauge.tscn` node `.` (HBoxContainer)

## Uses

[UiContent](UiContent.md)

## Used by

[CoreResources](CoreResources.md), [ResourceRow](ResourceRow.md)

## Tested by

[test_floating_hud](test_floating_hud.md)
