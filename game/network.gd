class_name Network
extends RefCounted
## The supply network: the core and built transmitters are relays. Relays within link range
## of each other can link; everything that can reach the core that way is connected. Any other
## building (turret, generator, blueprint) hangs off the nearest connected relay in reach.
##
## Two structures over the connected relays (user, 2026-12-16, transmitter mesh):
## - the **tree**: each relay's first hop toward the core (fewest hops). The supply scheduler
##   orders and serves connections along it (parent_of, children).
## - the **mesh**: the links packets travel. Each relay links to its [member mesh_neighbors]
##   nearest relays in reach (a link counts if either end picks it), plus its tree link, so
##   parallel chains and loops share the load and a lost transmitter can be routed round.
## Packets choose their way one relay at a time ([method next_hops]): any link that brings them
## one hop closer to their destination.
## Pure data, rebuilt from a BuildingLayout whenever buildings change, so it can be tested.

## Relay id of the core (building slots are 0 and up).
const CORE: int = -2
const NONE: int = -1

## How far a relay reaches: to other relays, and to the buildings it supplies.
var link_range: float = 24.0
## How many of its nearest relays in reach each relay links to (0: the tree only).
var mesh_neighbors: int = 4
var core_position: Vector2 = Vector2.ZERO

# Connected relays: relay id -> the next relay toward the core in the tree (the core: NONE).
var _toward_core: Dictionary[int, int] = {}
# Building slot -> the connected relay it hangs off (a connected transmitter is its own).
var _anchor: Dictionary[int, int] = {}
var _positions: Dictionary[int, Vector2] = {}
# Connected relay -> the relays it is linked to in the mesh, in relay order.
var _neighbors: Dictionary[int, Array] = {}
# Every link's two end positions, both ways round, for has_link.
var _link_ends: Dictionary[PackedVector2Array, bool] = {}
# The same for the planned network, where blueprint transmitters relay too: what the network
# will look like once every blueprint is built (placement previews show it).
var _planned_toward_core: Dictionary[int, int] = {}
var _planned_anchor: Dictionary[int, int] = {}
# Relay -> what hangs directly off it in the tree, sorted (built at rebuild: asked for on
# every packet).
var _children: Dictionary[int, Array] = {}
# The same for the planned network (only whether a relay carries anything is asked).
var _planned_children: Dictionary[int, Array] = {}
# Relays bucketed by link_range cells, built and planned, so "the relays in reach" looks at the
# 3x3 cells round a point instead of every relay (rebuilds were ~10 ms at 560 buildings, run
# 14). _order keeps each relay's place in its dictionary, so ties go the same way every time.
var _built_grid: Dictionary[Vector2i, Array] = {}
var _planned_grid: Dictionary[Vector2i, Array] = {}
var _order: Dictionary[int, int] = {}
var _planned_order: Dictionary[int, int] = {}
# Destination relay -> (relay -> hops to it over the mesh), worked out when first asked.
var _hops: Dictionary[int, Dictionary] = {}
# Vector2i(relay, destination relay) -> the relays one hop closer, worked out when first asked.
var _steps: Dictionary[Vector2i, Array] = {}
# Destination relay -> the core's steps toward it, all worked out at once (the core asks for
# every destination when its links fill up: one search per destination after a mesh change
# was ~15 ms at 250 relays).
var _core_steps: Dictionary[int, Array] = {}
## Goes up by one at every rebuild, so callers can tell their cached views went stale.
var version: int = 0


func _init(core_at: Vector2 = Vector2.ZERO, reach: float = 24.0) -> void:
	core_position = core_at
	link_range = reach
	# Before the first building the core is already the one relay.
	_positions[CORE] = core_at
	_toward_core = {CORE: NONE}
	_planned_toward_core = {CORE: NONE}
	_built_grid = _grid_of(_toward_core)
	_order = _order_of(_toward_core)
	_planned_grid = _grid_of(_planned_toward_core)
	_planned_order = _order_of(_planned_toward_core)
	_neighbors = {CORE: []}


## Recomputes links and connections from [param layout].
func rebuild(layout: BuildingLayout) -> void:
	_positions.clear()
	_positions[CORE] = core_position
	var built_relays: Array[int] = []
	var all_relays: Array[int] = []
	for slot: int in layout.slots():
		_positions[slot] = layout.position_of(slot)
		if layout.kind_of(slot) == BuildingCatalog.TRANSMITTER:
			all_relays.append(slot)
			if layout.is_built(slot):
				built_relays.append(slot)
	_toward_core = _spread(built_relays)
	_built_grid = _grid_of(_toward_core)
	_order = _order_of(_toward_core)
	_anchor = _anchors(layout, _toward_core, _built_grid, _order)
	var mesh: Dictionary[int, Array] = _mesh()
	if mesh != _neighbors:
		# Hop counts only depend on the relays' links: placing a turret keeps them (working
		# them out again for every destination was ~50 ms at 700 buildings).
		_hops.clear()
		_steps.clear()
		_core_steps.clear()
	_neighbors = mesh
	_planned_toward_core = _spread(all_relays)
	_planned_grid = _grid_of(_planned_toward_core)
	_planned_order = _order_of(_planned_toward_core)
	_planned_anchor = _anchors(layout, _planned_toward_core, _planned_grid, _planned_order)
	_children = _children_of(_toward_core, _anchor)
	_planned_children = _children_of(_planned_toward_core, _planned_anchor)
	version += 1
	_link_ends.clear()
	for link: PackedVector2Array in links():
		_link_ends[link] = true
		_link_ends[PackedVector2Array([link[1], link[0]])] = true


## The planned relay (the core or a transmitter, built or blueprint, that is or will be
## connected) a new building at [param at] would hang off: the nearest one in reach, or NONE.
func planned_anchor_at(at: Vector2) -> int:
	return _nearest_in(at, _planned_grid, _planned_order)


## The nearest planned relay at any distance (to show how far off a building out of reach is).
func nearest_planned_relay(at: Vector2) -> int:
	return _nearest(at, _planned_toward_core, INF)


## Whether [param slot] will be connected once every blueprint is built.
func is_planned_linked(slot: int) -> bool:
	return _planned_anchor.has(slot)


## Whether [param id] is a planned relay (connected, or will be once blueprints are built).
func is_planned_relay(id: int) -> bool:
	return _planned_toward_core.has(id)


## Where relay or building [param id] stands (the core for CORE).
func position_of(id: int) -> Vector2:
	return _positions.get(id, core_position)


# Breadth-first from the core through [param relays] in reach of each other, so each relay's
# way home is a shortest hop chain. Returns relay -> next relay toward the core. Among relays
# reached at the same step, the earlier in [param relays] goes first.
func _spread(relays: Array[int]) -> Dictionary[int, int]:
	var toward: Dictionary[int, int] = {CORE: NONE}
	var rank: Dictionary[int, int] = {}
	for relay: int in relays:
		rank[relay] = rank.size()
	var grid: Dictionary[Vector2i, Array] = _grid_of(rank)
	var frontier: Array[int] = [CORE]
	var next: int = 0
	while next < frontier.size():
		var current: int = frontier[next]
		next += 1
		var reached: Array[int] = []
		for relay: int in _in_reach(_positions[current], grid):
			if not toward.has(relay):
				reached.append(relay)
		reached.sort_custom(func(a: int, b: int) -> bool: return rank[a] < rank[b])
		for relay: int in reached:
			toward[relay] = current
			frontier.append(relay)
	return toward


# Connected relay -> its mesh links: its mesh_neighbors nearest connected relays in reach (ties:
# relay order), the relays that picked it, and its tree link.
func _mesh() -> Dictionary[int, Array]:
	var mesh: Dictionary[int, Array] = {}
	for relay: int in _toward_core:
		mesh[relay] = []
	for relay: int in _toward_core:
		var at: Vector2 = _positions[relay]
		var near: Array[int] = _in_reach(at, _built_grid)
		near.erase(relay)
		near.sort_custom(func(a: int, b: int) -> bool:
			var da: float = _positions[a].distance_squared_to(at)
			var db: float = _positions[b].distance_squared_to(at)
			return da < db or (da == db and _order[a] < _order[b]))
		for i: int in mini(mesh_neighbors, near.size()):
			_join(mesh, relay, near[i])
		if _toward_core[relay] != NONE:
			_join(mesh, relay, _toward_core[relay])
	for relay: int in mesh:
		mesh[relay].sort_custom(func(a: int, b: int) -> bool: return _order[a] < _order[b])
	return mesh


static func _join(mesh: Dictionary[int, Array], a: int, b: int) -> void:
	if not mesh[a].has(b):
		mesh[a].append(b)
		mesh[b].append(a)


# Each building -> the relay in [param toward] it hangs off (a relay: itself).
func _anchors(layout: BuildingLayout, toward: Dictionary[int, int], grid: Dictionary[Vector2i, Array],
		order: Dictionary[int, int]) -> Dictionary[int, int]:
	var anchors: Dictionary[int, int] = {}
	for slot: int in layout.slots():
		if toward.has(slot):
			anchors[slot] = slot
			continue
		var best: int = _nearest_in(_positions[slot], grid, order)
		if best != NONE:
			anchors[slot] = best
	return anchors


func _cell_of(at: Vector2) -> Vector2i:
	return Vector2i(floori(at.x / link_range), floori(at.y / link_range))


# [param relays]' keys bucketed by cell, in their dictionary order.
func _grid_of(relays: Dictionary) -> Dictionary[Vector2i, Array]:
	var grid: Dictionary[Vector2i, Array] = {}
	for relay: int in relays:
		var cell: Vector2i = _cell_of(_positions[relay])
		if not grid.has(cell):
			grid[cell] = []
		grid[cell].append(relay)
	return grid


static func _order_of(relays: Dictionary[int, int]) -> Dictionary[int, int]:
	var order: Dictionary[int, int] = {}
	for relay: int in relays:
		order[relay] = order.size()
	return order


# The relays of [param grid] within link_range of [param at] (in no particular order).
func _in_reach(at: Vector2, grid: Dictionary[Vector2i, Array]) -> Array[int]:
	var result: Array[int] = []
	var center: Vector2i = _cell_of(at)
	for dy: int in range(-1, 2):
		for dx: int in range(-1, 2):
			var cell: Vector2i = Vector2i(center.x + dx, center.y + dy)
			if not grid.has(cell):
				continue
			for relay: int in grid[cell]:
				if _positions[relay].distance_to(at) <= link_range:
					result.append(relay)
	return result


# The nearest relay of [param grid] within link_range of [param at] (ties: the earlier one in
# [param order]), or NONE.
func _nearest_in(at: Vector2, grid: Dictionary[Vector2i, Array], order: Dictionary[int, int]) -> int:
	var best: int = NONE
	var best_distance: float = INF
	for relay: int in _in_reach(at, grid):
		var distance: float = _positions[relay].distance_to(at)
		if distance > best_distance or (distance == best_distance and order[relay] > order[best]):
			continue
		best = relay
		best_distance = distance
	return best


func _nearest(at: Vector2, relays: Dictionary[int, int], reach: float) -> int:
	var best: int = NONE
	var best_distance: float = INF
	for relay: int in relays:
		var distance: float = _positions[relay].distance_to(at)
		if distance <= reach and distance < best_distance:
			best = relay
			best_distance = distance
	return best


func is_linked(slot: int) -> bool:
	return _anchor.has(slot)


## Whether [param id] is a connected relay (the core, or a built transmitter linked to it).
func is_relay(id: int) -> bool:
	return _toward_core.has(id)


## The connected relay a building hangs off (a connected transmitter: itself), or NONE.
func relay_of(slot: int) -> int:
	return _anchor.get(slot, NONE)


## The next relay toward the core in the tree from connected relay [param relay] (NONE for
## the core).
func parent_of(relay: int) -> int:
	return _toward_core.get(relay, NONE)


## What hangs directly off [param relay] in the tree: the relays whose first hop home it is and
## the other buildings linked to it, in slot order.
func children(relay: int) -> Array[int]:
	var result: Array[int] = []
	result.assign(_children.get(relay, []))
	return result


## The relays connected relay [param relay] is linked to in the mesh, in relay order.
func neighbors(relay: int) -> Array[int]:
	var result: Array[int] = []
	result.assign(_neighbors.get(relay, []))
	return result


## Whether relay [param relay] (built or blueprint) has nothing hanging off it in the planned
## network: no building or other relay links through it, so moving it cuts nothing off.
func carries_nothing(relay: int) -> bool:
	return relay != CORE and not _planned_children.has(relay)


# relay -> its relays one hop further out, then its other buildings, in slot order.
static func _children_of(toward: Dictionary[int, int], anchor: Dictionary[int, int]) -> Dictionary[int, Array]:
	var result: Dictionary[int, Array] = {}
	for other: int in toward:
		var parent: int = toward[other]
		if parent != NONE:
			if not result.has(parent):
				result[parent] = []
			result[parent].append(other)
	for slot: int in anchor:
		var relay: int = anchor[slot]
		if relay != slot:
			if not result.has(relay):
				result[relay] = []
			result[relay].append(slot)
	for relay: int in result:
		result[relay].sort()
	return result


## Where a packet standing at [param node] (the core, a connected relay, or the linked building
## it set out from) may go next on its way to [param target] (a building slot, or CORE): every
## node one hop closer, in relay order. A building leaves by its own relay; the target's relay
## hands the packet to the target. Empty when [param target] can't be reached from there, or
## when [param node] is a relay and the target itself.
func next_hops(node: int, target: int) -> Array[int]:
	var result: Array[int] = []
	if not _toward_core.has(node):
		var own: int = _anchor.get(node, NONE)
		if own != NONE:
			result.append(own)
		return result
	if node == target:
		return result
	var destination: int = CORE if target == CORE else _anchor.get(target, NONE)
	if destination == NONE:
		return result
	if node == destination:
		result.append(target)
		return result
	result.assign(_steps_toward(node, destination))
	return result


# The relays linked to [param relay] one hop closer to [param destination] (cached).
func _steps_toward(relay: int, destination: int) -> Array:
	if relay == CORE:
		if _core_steps.is_empty():
			_core_steps = _steps_from(CORE)
		return _core_steps.get(destination, [])
	var key: Vector2i = Vector2i(relay, destination)
	if _steps.has(key):
		return _steps[key]
	var field: Dictionary = _hops_to(destination)
	var steps: Array = []
	if field.has(relay):
		var closer: int = field[relay] - 1
		for other: int in _neighbors[relay]:
			if field.get(other, -1) == closer:
				steps.append(other)
	_steps[key] = steps
	return steps


# Every destination relay -> [param relay]'s steps toward it: its neighbors one hop closer,
# from one search out of [param relay] and one out of each neighbor (hops are the same both
# ways), in place of a search per destination.
func _steps_from(relay: int) -> Dictionary[int, Array]:
	var result: Dictionary[int, Array] = {}
	var own: Dictionary = _hops_to(relay)
	var near: Array[Dictionary] = []
	for other: int in _neighbors[relay]:
		near.append(_hops_to(other))
	for destination: int in own:
		if destination == relay:
			continue
		var closer: int = own[destination] - 1
		var steps: Array = []
		for i: int in near.size():
			if near[i].get(destination, -1) == closer:
				steps.append(_neighbors[relay][i])
		result[destination] = steps
	return result


# Relay -> hops to [param destination] over the mesh (breadth-first from it; cached).
func _hops_to(destination: int) -> Dictionary:
	if _hops.has(destination):
		return _hops[destination]
	var field: Dictionary[int, int] = {destination: 0}
	var frontier: Array[int] = [destination]
	var next: int = 0
	while next < frontier.size():
		var current: int = frontier[next]
		next += 1
		for other: int in _neighbors[current]:
			if not field.has(other):
				field[other] = field[current] + 1
				frontier.append(other)
	_hops[destination] = field
	return field


## One shortest way from [param from] (CORE or a linked building slot) to [param to] (a slot,
## or CORE) as waypoints, taking the first choice at every relay (packets choose by link load
## as they go). Empty if there is no way.
func path(from: int, to: int) -> PackedVector2Array:
	var points: PackedVector2Array = PackedVector2Array([position_of(from)])
	var node: int = from
	var hops: Array[int] = next_hops(node, to)
	while not hops.is_empty():
		node = hops[0]
		points.append(position_of(node))
		if node == to or points.size() > _toward_core.size() + 2:
			break
		hops = next_hops(node, to)
	return points if node == to else PackedVector2Array()


## Whether a link joins [param a] and [param b] (either way round): packets may only travel
## links that still exist.
func has_link(a: Vector2, b: Vector2) -> bool:
	return _link_ends.has(PackedVector2Array([a, b]))


## Line segments to draw: every mesh link between connected relays, and each other linked
## building to its relay.
func links() -> Array[PackedVector2Array]:
	var result: Array[PackedVector2Array] = []
	for relay: int in _neighbors:
		for other: int in _neighbors[relay]:
			if _order[relay] < _order[other]:
				result.append(PackedVector2Array([_positions[relay], _positions[other]]))
	for slot: int in _anchor:
		if _anchor[slot] != slot:
			result.append(PackedVector2Array([_positions[slot], _positions[_anchor[slot]]]))
	return result
