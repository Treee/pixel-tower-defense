# StatisticsText

`game/ui/statistics_text.gd` · extends `RefCounted`

The statistics window's tables as text rows: only measured numbers (the wave log, the resource flows, the network), nothing estimated. Static and pure, unit tested.

## Constants

`WAVE_HEADERS: PackedStringArray`, `NETWORK_KIND_ORDER: Array[int]`

## Methods

- `static wave_rows(records: Array[WaveLog.Record], limit: int) -> Array[PackedStringArray]`: One row per wave, newest first, at most *limit*: what came, what it cost and earned. Ammo and repair are build power sent; rubble and ore are earned (gross).
- `static economy_rows(resource_name: String, amount: int, cap: int, capped: bool, sources: Dictionary, net: float) -> Array[PackedStringArray]`: A resource's rows: [name, amount (/ cap), net per second], then one per flow source ["", source, rate], biggest income first. *sources*: rates per source as ResourceFlow gives them (uses negative).
- `static network_rows(stats: Dictionary) -> Array[PackedStringArray]`: The network's rows [label, value] from Buildings.network_stats.

## Private methods

`_sum`, `_at`, `_num`

## Uses

[BuildingCatalog](BuildingCatalog.md), [Buildings](Buildings.md), [CoreResources](CoreResources.md), [ResourceCatalog](ResourceCatalog.md), [WaveLog](WaveLog.md)

## Used by

[StatisticsWindow](StatisticsWindow.md)

## Tested by

[test_phase5](test_phase5.md)
