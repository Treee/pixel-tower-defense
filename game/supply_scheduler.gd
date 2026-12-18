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


func mode_of(relay: int) -> Mode:
	return _modes.get(relay, Mode.FIRST_COME)


func set_mode(relay: int, mode: Mode) -> void:
	_modes[relay] = mode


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


## The building below [param relay] that gets the next packet, or Network.NONE.
## [param waiting]: building slot -> since when it has needed a packet (only slots that do).
func pick(relay: int, network: Network, waiting: Dictionary[int, float]) -> int:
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


func _candidate(id: int, network: Network, waiting: Dictionary[int, float]) -> int:
	if network.is_relay(id):
		return pick(id, network, waiting)
	return id if waiting.has(id) else Network.NONE
