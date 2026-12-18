class_name LinkGate
extends RefCounted
## Link capacity for the supply network: each link lets at most [member capacity] packets
## per second in, per direction. A packet that finds its next link busy waits at the relay
## until the link frees up. Links are named by their two end points, so moved buildings simply
## start new links. It also measures how busy each link is (see load), for drawing.
## Pure data, so it can be tested.

## Packets per second one link lets in, per direction (0 = unlimited).
var capacity: float = 4.0

# End point -> how much that node widens the links touching it (levelled transmitters); a link
# uses the larger of its two ends.
var _node_scale: Dictionary[Vector2, float] = {}

# Link key -> the clock time from which it lets the next packet in.
var _free_at: Dictionary[Vector4, float] = {}
# A busy link may catch up on slots it fell this far behind on (game seconds), so long frame
# steps (3x speed, a heavy fight) don't lower its throughput below capacity: several packets
# can enter in one frame. A link idle for longer starts fresh, IDLE_SLACK back (frame rounding
# only, so no real burst from idle).
# Was 0.05, which let only about one packet per frame through at 3x: links ran at half their
# capacity in big fights (run 13, 2026-12-15).
const CATCH_UP: float = 0.25
const IDLE_SLACK: float = 0.05
## Seconds over which the load meter forgets old packets (an exponential average).
const LOAD_MEMORY: float = 2.0

# Link key -> Vector2(packets per second as last measured, clock time of that measurement).
var _rate: Dictionary[Vector4, Vector2] = {}


func _init(packets_per_second: float = 4.0) -> void:
	capacity = packets_per_second


## True when a packet could enter the link from [param from] to [param to] at [param now].
func is_free(from: Vector2, to: Vector2, now: float) -> bool:
	return capacity <= 0.0 or _free_at.get(_key(from, to), -INF) <= now


## Lets a packet into the link if it is free, and returns whether it did.
func try_enter(from: Vector2, to: Vector2, now: float) -> bool:
	if not is_free(from, to, now):
		return false
	if capacity > 0.0:
		var key: Vector4 = _key(from, to)
		var last: float = _free_at.get(key, -INF)
		var start: float = last if last >= now - CATCH_UP else now - IDLE_SLACK
		_free_at[key] = start + 1.0 / capacity_of(from, to)
	var key_rate: Vector4 = _key(from, to)
	_rate[key_rate] = Vector2(_rate_at(key_rate, now) + 1.0 / LOAD_MEMORY, now)
	return true


## How busy the link from [param from] to [param to] has been lately: packets per second over
## capacity, 0 (idle) to 1 (full). An unlimited link reads 0.
func load(from: Vector2, to: Vector2, now: float) -> float:
	if capacity <= 0.0:
		return 0.0
	return clampf(_rate_at(_key(from, to), now) / capacity_of(from, to), 0.0, 1.0)


## Packets per second the link from [param from] to [param to] lets in: the base capacity,
## widened by the larger node scale of its two ends.
func capacity_of(from: Vector2, to: Vector2) -> float:
	return capacity * maxf(_node_scale.get(from, 1.0), _node_scale.get(to, 1.0))


## Widens every link touching [param point] by [param scale] (1 = no change).
func set_node_scale(point: Vector2, scale: float) -> void:
	if scale <= 1.0:
		_node_scale.erase(point)
	else:
		_node_scale[point] = scale


## Forgets every node scale (before setting them again after the network changed).
func clear_node_scales() -> void:
	_node_scale.clear()


# Packets per second on a link, decayed to [param now].
func _rate_at(key: Vector4, now: float) -> float:
	var last: Vector2 = _rate.get(key, Vector2.ZERO)
	return last.x * exp(-(now - last.y) / LOAD_MEMORY)


## Drops links that have been idle since before [param now], so the record stays small.
func forget_idle(now: float) -> void:
	for key: Vector4 in _free_at.keys():
		if _free_at[key] < now - 1.0:
			_free_at.erase(key)
	for key: Vector4 in _rate.keys():
		if _rate_at(key, now) < 0.01:
			_rate.erase(key)


static func _key(from: Vector2, to: Vector2) -> Vector4:
	return Vector4(from.x, from.y, to.x, to.y)
