# AlertBoard

`game/ui/alert_board.gd` · extends `RefCounted`

What the alert strip shows. Two sources: building problems (Buildings.problems), grouped by kind into one alert each, gone as soon as nothing has that problem; and events (the core hit, a den woke) that stay for a while, merged by id so repeats extend one alert instead of stacking. Every entry can carry a world position for Locate. Pure data, unit tested.

## Constants

- `PROBLEM_SYMBOLS: Array[StringName] = [&"ruin", &"emp", &"no_ammo", &"full", &"idle"]`: A problem's picture and urgency, by Buildings.Problem.
- `MAX_ENTRIES: int = 12`: Entries kept per alert (the list shows these; the count stays exact).

Also: `PROBLEM_SEVERITY: Array[BuildingInfo.Severity]`

## Methods

- `set_problems(problems: Array[Dictionary]) -> void`: Takes the latest Buildings.problems(): [{slot, kind, at, problem}].
- `raise(id: StringName, symbol: StringName, severity: BuildingInfo.Severity, title: String, text: String, at: Variant, now_msec: int, seconds: float, arrow: bool = false) -> void`: An event worth telling: shown for *seconds* from *now_msec*; one with the same *id* is extended (and its title replaced) instead of added again.
- `alerts(now_msec: int) -> Array[Alert]`: What to show at *now_msec*: live events (newest trouble first by severity), then the problem groups, most urgent first. Expired events are dropped.

## class Alert extends `RefCounted`

### Properties

- `id: StringName = &""`
- `symbol: StringName = &"alert"`
- `severity: BuildingInfo.Severity = BuildingInfo.Severity.WARNING`
- `title: String = ""`
- `count: int = 0`: How many things it covers (buildings, or events merged into it).
- `entries: Array[Dictionary] = []`: [{text, at}] with at a world position (or absent).
- `until_msec: int = 0`: Events: real-time milliseconds it lasts until (0 = a problem alert, lasts while true).
- `arrow: bool = false`: Events: whether it is a threat worth an arrow when off screen.

## Uses

[BuildingCatalog](BuildingCatalog.md), [BuildingInfo](BuildingInfo.md), [Buildings](Buildings.md)

## Used by

[AlertStrip](AlertStrip.md), [ExceptionOverlay](ExceptionOverlay.md), [Hud](Hud.md), [Minimap](Minimap.md), [ScaleBase](ScaleBase.md)

## Tested by

[test_alerts](test_alerts.md)
