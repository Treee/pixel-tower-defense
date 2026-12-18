class_name ResourceFlow
extends RefCounted
## Measures how fast each resource comes in and goes out, per source (RunState's
## resource_flowed: "Salvage", "Construction", ...), for the HUD: the rate per source, the net
## rate (velocity) and how fast the net rate itself changes (acceleration, the trend).
## Flows are summed over a sample period of game time; rates are smoothed across samples.
## Pure data, so it can be unit tested.

## Game seconds per sample.
var sample_period: float = 1.0
## How much a new sample moves the smoothed rates (1.0 = no smoothing).
var smoothing: float = 0.35

# Resource -> source -> amount flowed in the current sample (signed).
var _pending: Dictionary[int, Dictionary] = {}
# Resource -> source -> smoothed rate per second (signed).
var _rates: Dictionary[int, Dictionary] = {}
# Resource -> smoothed change of the net rate per second.
var _trends: Dictionary[int, float] = {}
var _elapsed: float = 0.0


## Records [param amount] of [param resource] flowing in (positive) or out (negative)
## because of [param source].
func record(resource: int, source: String, amount: int) -> void:
	var sources: Dictionary = _pending.get_or_add(resource, {})
	sources[source] = sources.get(source, 0.0) + float(amount)


## Advances game time; closes a sample every [member sample_period].
func advance(delta: float) -> void:
	_elapsed += delta
	while _elapsed >= sample_period:
		_elapsed -= sample_period
		_close_sample()


## Smoothed rate per second of [param resource] from [param source] (negative: a use).
func rate(resource: int, source: String) -> float:
	return (_rates.get(resource, {}) as Dictionary).get(source, 0.0)


## Every source of [param resource] seen so far, with its smoothed rate per second.
func sources(resource: int) -> Dictionary:
	return (_rates.get(resource, {}) as Dictionary).duplicate()


## Total coming in per second.
func made(resource: int) -> float:
	var total: float = 0.0
	for value: float in sources(resource).values():
		total += maxf(value, 0.0)
	return total


## Total going out per second (a positive number).
func used(resource: int) -> float:
	var total: float = 0.0
	for value: float in sources(resource).values():
		total -= minf(value, 0.0)
	return total


## Net change per second (velocity).
func net(resource: int) -> float:
	return made(resource) - used(resource)


## How fast the net rate changes, per second (acceleration).
func trend(resource: int) -> float:
	return _trends.get(resource, 0.0)


func _close_sample() -> void:
	var resources: Array[int] = []
	for resource: int in _rates:
		resources.append(resource)
	for resource: int in _pending:
		if not resources.has(resource):
			resources.append(resource)
	for resource: int in resources:
		var before: float = net(resource)
		var rates: Dictionary = _rates.get_or_add(resource, {})
		var flowed: Dictionary = _pending.get(resource, {})
		for source: String in flowed:
			if not rates.has(source):
				rates[source] = 0.0
		for source: String in rates:
			var sampled: float = flowed.get(source, 0.0) / sample_period
			rates[source] = lerpf(rates[source], sampled, smoothing)
		var change: float = (net(resource) - before) / sample_period
		_trends[resource] = lerpf(_trends.get(resource, 0.0), change, smoothing)
	_pending.clear()
