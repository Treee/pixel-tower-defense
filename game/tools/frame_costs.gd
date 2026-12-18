class_name FrameCosts
extends RefCounted
## CPU time per part of the game, summed over one frame, for finding lag spikes (2026-12-15).
## A part wraps its work: `var t: int = Time.get_ticks_usec()` ... `FrameCosts.add(&"name", t)`;
## main reads and clears the totals once a frame (take) and logs a frame that ran long.
## Static, so any node can report without a reference to another.

static var _costs: Dictionary[StringName, int] = {}
## The totals the last take() returned (one frame's), for scenario tests and other readers
## that come after main.
static var last: Dictionary[StringName, int] = {}


## Adds the time since [param started_usec] (a Time.get_ticks_usec() reading) to [param part].
static func add(part: StringName, started_usec: int) -> void:
	_costs[part] = _costs.get(part, 0) + Time.get_ticks_usec() - started_usec


## This frame's totals (part -> microseconds), and starts the next frame's.
static func take() -> Dictionary[StringName, int]:
	var costs: Dictionary[StringName, int] = _costs
	_costs = {}
	last = costs
	return costs


## The parts costing at least [param min_usec], biggest first: "bot 42.1 ms, buildings 3.0 ms".
static func describe(costs: Dictionary[StringName, int], min_usec: int = 500) -> String:
	var parts: Array[StringName] = []
	for part: StringName in costs:
		if costs[part] >= min_usec:
			parts.append(part)
	parts.sort_custom(func(a: StringName, b: StringName) -> bool: return costs[a] > costs[b])
	var text: PackedStringArray = []
	for part: StringName in parts:
		text.append("%s %.1f ms" % [part, costs[part] / 1000.0])
	return ", ".join(text) if not text.is_empty() else "no CPU part over %.1f ms" % (min_usec / 1000.0)
