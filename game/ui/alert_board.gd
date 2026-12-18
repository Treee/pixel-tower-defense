class_name AlertBoard
extends RefCounted
## What the alert strip shows. Two sources: building problems (Buildings.problems), grouped by
## kind into one alert each, gone as soon as nothing has that problem; and events (the core
## hit, a den woke) that stay for a while, merged by id so repeats extend one alert instead of
## stacking. Every entry can carry a world position for Locate. Pure data, unit tested.

## A problem's picture and urgency, by Buildings.Problem.
const PROBLEM_SYMBOLS: Array[StringName] = [&"ruin", &"unlinked", &"emp", &"no_ammo", &"full", &"idle"]
const PROBLEM_SEVERITY: Array[BuildingInfo.Severity] = [BuildingInfo.Severity.DANGER, BuildingInfo.Severity.WARNING,
	BuildingInfo.Severity.WARNING, BuildingInfo.Severity.WARNING, BuildingInfo.Severity.OK, BuildingInfo.Severity.OK]
## Entries kept per alert (the list shows these; the count stays exact).
const MAX_ENTRIES: int = 12


class Alert:
	extends RefCounted
	var id: StringName = &""
	var symbol: StringName = &"alert"
	var severity: BuildingInfo.Severity = BuildingInfo.Severity.WARNING
	var title: String = ""
	## How many things it covers (buildings, or events merged into it).
	var count: int = 0
	## [{text, at}] with at a world position (or absent).
	var entries: Array[Dictionary] = []
	## Events: real-time milliseconds it lasts until (0 = a problem alert, lasts while true).
	var until_msec: int = 0
	## Events: whether it is a threat worth an arrow when off screen.
	var arrow: bool = false


var _problems: Array[Alert] = []
var _events: Dictionary[StringName, Alert] = {}


## Takes the latest Buildings.problems(): [{slot, kind, at, problem}].
func set_problems(problems: Array[Dictionary]) -> void:
	var groups: Dictionary[int, Alert] = {}
	for item: Dictionary in problems:
		var problem: int = item["problem"]
		if not groups.has(problem):
			var alert: Alert = Alert.new()
			alert.id = StringName("problem_%d" % problem)
			alert.symbol = PROBLEM_SYMBOLS[problem]
			alert.severity = PROBLEM_SEVERITY[problem]
			groups[problem] = alert
		var group: Alert = groups[problem]
		group.count += 1
		if group.entries.size() < MAX_ENTRIES:
			group.entries.append({"text": "%s #%d" % [BuildingCatalog.NAMES[item["kind"]], item["slot"]], "at": item["at"]})
	_problems.clear()
	var order: Array[int] = groups.keys()
	order.sort()
	for problem: int in order:
		var alert: Alert = groups[problem]
		alert.title = "%s: %d" % [Buildings.PROBLEM_NAMES[problem], alert.count]
		_problems.append(alert)


## An event worth telling: shown for [param seconds] from [param now_msec]; one with the same
## [param id] is extended (and its title replaced) instead of added again.
func raise(id: StringName, symbol: StringName, severity: BuildingInfo.Severity, title: String, text: String,
		at: Variant, now_msec: int, seconds: float, arrow: bool = false) -> void:
	var alert: Alert = _events.get(id)
	if alert == null:
		alert = Alert.new()
		alert.id = id
		_events[id] = alert
	alert.symbol = symbol
	alert.severity = severity
	alert.title = title
	alert.arrow = arrow
	alert.count += 1
	alert.until_msec = now_msec + roundi(seconds * 1000.0)
	var entry: Dictionary = {"text": text}
	if at is Vector2:
		entry["at"] = at
	alert.entries.push_front(entry)
	if alert.entries.size() > MAX_ENTRIES:
		alert.entries.resize(MAX_ENTRIES)


## What to show at [param now_msec]: live events (newest trouble first by severity), then the
## problem groups, most urgent first. Expired events are dropped.
func alerts(now_msec: int) -> Array[Alert]:
	for id: StringName in _events.keys():
		if _events[id].until_msec <= now_msec:
			_events.erase(id)
	var events: Array[Alert] = []
	events.assign(_events.values())
	events.sort_custom(func(a: Alert, b: Alert) -> bool: return a.severity > b.severity)
	var result: Array[Alert] = events
	result.append_array(_problems)
	return result
