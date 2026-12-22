class_name SupplyScheduler
extends RefCounted
## Decides who gets the next packet of build power. Every relay (the core and each built
## transmitter) has its own mode and an ordered list of its connections (what hangs off it:
## buildings and further relays). A request is found by walking down from a relay:
## - FIRST_COME: the oldest request anywhere below the relay goes first (ties: list order);
## - ROUND_ROBIN: the relay serves its connections in list order, one packet per turn; a
##   connection that is a relay passes the turn on to its own connections by its own mode.
## Pure data (no nodes), so it can be unit tested; Network provides the structure.

enum Mode { FIRST_COME, ROUND_ROBIN }
const MODE_NAMES: Array[String] = ["First come", "Round robin"]

var _modes: Dictionary[int, Mode] = {}
# Relay -> its connections in the player's order (may still list ids that left; filtered on read).
var _orders: Dictionary[int, Array] = {}
# Relay -> the connection served last (round robin continues after it).
var _last: Dictionary[int, int] = {}
# Relay -> the Network.version its _orders entry was last checked against (connections are
# asked for on every packet, so they're only re-filtered after the network changed).
var _checked: Dictionary[int, int] = {}
# The tree numbered in pick order (see rank_of), worked out again after the network, a mode or
# an order changed: _index_key says for which (network.version, _changes).
var _changes: int = 0
var _index_key: Vector2i = Vector2i(-1, -1)
var _rank: Dictionary[int, int] = {}
var _end: Dictionary[int, int] = {}
var _first_come_below: Dictionary[int, bool] = {}
var _next_rank: int = 0


func mode_of(relay: int) -> Mode:
	return _modes.get(relay, Mode.FIRST_COME)


func set_mode(relay: int, mode: Mode) -> void:
	_modes[relay] = mode
	_changes += 1


func toggle_mode(relay: int) -> void:
	set_mode(relay, Mode.ROUND_ROBIN if mode_of(relay) == Mode.FIRST_COME else Mode.FIRST_COME)


## [param relay]'s current connections in the player's order; new ones join at the end.
func connections(relay: int, network: Network) -> Array[int]:
	var result: Array[int] = []
	result.assign(_ordered(relay, network))
	return result


# The relay's ordered connections, kept in _orders (don't change the returned array).
func _ordered(relay: int, network: Network) -> Array:
	if _checked.get(relay, -1) == network.version and _orders.has(relay):
		return _orders[relay]
	_checked[relay] = network.version
	var current: Array[int] = network.children(relay)
	var ordered: Array[int] = []
	for id: int in _orders.get(relay, []):
		if current.has(id):
			ordered.append(id)
	for id: int in current:
		if not ordered.has(id):
			ordered.append(id)
	_orders[relay] = ordered
	return ordered


## Moves [param id] [param step] places in [param relay]'s list (negative: earlier).
func move_connection(relay: int, id: int, step: int, network: Network) -> void:
	var ordered: Array[int] = connections(relay, network)
	var from: int = ordered.find(id)
	if from < 0:
		return
	var to: int = clampi(from + step, 0, ordered.size() - 1)
	ordered.remove_at(from)
	ordered.insert(to, id)
	_orders[relay] = ordered
	_changes += 1


## The building that gets the next packet among [param relay] itself (a transmitter wanting
## repairs) and everything below it, or Network.NONE.
## [param waiting]: building slot -> since when it has needed a packet (only slots that do).
func pick(relay: int, network: Network, waiting: Dictionary[int, float]) -> int:
	return _candidate(relay, network, waiting)


# The pick among what hangs below [param relay], by its mode.
func _pick_below(relay: int, network: Network, waiting: Dictionary[int, float]) -> int:
	var ordered: Array = _ordered(relay, network)
	if ordered.is_empty():
		return Network.NONE
	if mode_of(relay) == Mode.FIRST_COME:
		var best: int = Network.NONE
		for id: int in ordered:
			var candidate: int = _candidate(id, network, waiting)
			if candidate != Network.NONE and (best == Network.NONE or waiting[candidate] < waiting[best]):
				best = candidate
		return best
	var start: int = ordered.find(_last.get(relay, Network.NONE)) + 1
	for i: int in ordered.size():
		var candidate: int = _candidate(int(ordered[(start + i) % ordered.size()]), network, waiting)
		if candidate != Network.NONE:
			return candidate
	return Network.NONE


## Records that [param slot] was sent a packet: every relay above it moves its turn on.
func served(slot: int, network: Network) -> void:
	var child: int = slot
	var relay: int = network.relay_of(slot)
	while relay != Network.NONE:
		_last[relay] = child
		child = relay
		relay = network.parent_of(relay)


## Forgets a building that was sold (its mode and order if it was a relay).
func forget(id: int) -> void:
	_modes.erase(id)
	_orders.erase(id)
	_last.erase(id)
	_checked.erase(id)
	_changes += 1


# A relay competes with what hangs below it: the older of its own request (a transmitter
# wanting repairs) and its connections' pick; a tie goes to the relay. (Until 2026-12-22 a relay
# was never picked itself, so damaged transmitters never healed.)
func _candidate(id: int, network: Network, waiting: Dictionary[int, float]) -> int:
	if not network.is_relay(id):
		return id if waiting.has(id) else Network.NONE
	var below: int = _pick_below(id, network, waiting)
	if waiting.has(id) and (below == Network.NONE or waiting[id] <= waiting[below]):
		return id
	return below


## Which numbering rank_of and span_of give now: it changes whenever they may.
func index_key(network: Network) -> Vector2i:
	_index(network)
	return _index_key


## [param slot]'s place in pick order: the tree walked from the core, a relay before its
## connections and those in its list order, so among requests of the same age a First come
## relay picks the lower rank. -1 for a building not connected (and the core, never a target).
func rank_of(slot: int, network: Network) -> int:
	_index(network)
	return -1 if slot == Network.CORE else _rank.get(slot, -1)


## How many ranks there are (every rank_of is below it).
func rank_count(network: Network) -> int:
	_index(network)
	return _next_rank


## The ranks below [param relay]: from x up to (not including) y; empty if it isn't connected.
func span_of(relay: int, network: Network) -> Vector2i:
	_index(network)
	return Vector2i(_rank[relay], _end[relay]) if _end.has(relay) else Vector2i.ZERO


## Whether every relay from [param relay] down is First come: then pick() is simply the oldest
## request in span_of(relay), ties to the lower rank (SupplyQueue picks that way, fast).
func all_first_come(relay: int, network: Network) -> bool:
	_index(network)
	return _first_come_below.get(relay, false)


func _index(network: Network) -> void:
	var key: Vector2i = Vector2i(network.version, _changes)
	if key == _index_key:
		return
	_index_key = key
	_rank.clear()
	_end.clear()
	_first_come_below.clear()
	_next_rank = 0
	_number(Network.CORE, network)


# Numbers [param relay] and everything below it; returns whether all of it is First come.
func _number(relay: int, network: Network) -> bool:
	_rank[relay] = _next_rank
	_next_rank += 1
	var first_come: bool = mode_of(relay) == Mode.FIRST_COME
	for id: int in _ordered(relay, network):
		if network.is_relay(id):
			first_come = _number(id, network) and first_come
		else:
			_rank[id] = _next_rank
			_next_rank += 1
	_end[relay] = _next_rank
	_first_come_below[relay] = first_come
	return first_come
