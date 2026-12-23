class_name Network
extends RefCounted
## The power grid's shape (DESIGN.md "Power grid", 2026-12-23): the core and built
## transmitters are relays. Relays within link range of each other can link; everything that
## can reach the core that way is connected. Any other building (turret, generator, blueprint)
## hangs off the nearest connected relay in reach. Links carry no load: they only decide who is
## connected (and Buildings draws the build power flowing along them).
##
## The drawn links are the **tree**: each relay's first hop toward the core (fewest hops;
## parent_of, children), and each other building to its relay; Buildings draws the flow along
## them. Any two relays in reach of each other are joined though (user, 2026-12-23: no mesh), so
## power goes round a dark transmitter whenever another relay in reach carries on
## (relays_in_reach; Buildings walks it).
## Pure data, so it can be tested. rebuild() redoes everything (a transmitter built, wrecked,
## sold or moved); add_building / remove_building change only what one placed or sold building
## touches, since a turret or a blueprint transmitter leaves the connected relays as they are.

## Relay id of the core (building slots are 0 and up).
const CORE: int = -2
const NONE: int = -1

## How far a relay reaches: to other relays, and to the buildings it supplies.
var link_range: float = 24.0
var core_position: Vector2 = Vector2.ZERO

# Connected relays: relay id -> the next relay toward the core in the tree (the core: NONE).
var _toward_core: Dictionary[int, int] = {}
# Building slot -> the connected relay it hangs off (a connected transmitter is its own).
var _anchor: Dictionary[int, int] = {}
var _positions: Dictionary[int, Vector2] = {}
# The same for the planned network, where blueprint transmitters relay too: what the network
# will look like once every blueprint is built (placement previews show it).
var _planned_toward_core: Dictionary[int, int] = {}
var _planned_anchor: Dictionary[int, int] = {}
# Relay -> what hangs directly off it in the tree, sorted (built at rebuild).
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
	_children = _children_of(_toward_core, _anchor)
	_rebuild_planned(layout, all_relays)
	version += 1


## Adds [param slot], just placed in [param layout]: any building but a built transmitter (those
## come in through rebuild). A turret or generator only hangs off its relays; a blueprint
## transmitter also redoes the planned network, which it may extend.
func add_building(layout: BuildingLayout, slot: int) -> void:
	_positions[slot] = layout.position_of(slot)
	_attach(slot, _anchor, _children, _built_grid, _order)
	if layout.kind_of(slot) == BuildingCatalog.TRANSMITTER:
		_rebuild_planned(layout, _transmitters(layout))
	else:
		_attach(slot, _planned_anchor, _planned_children, _planned_grid, _planned_order)
	version += 1


## Takes out [param slot], already gone from [param layout]: anything but a connected relay
## (losing one of those needs rebuild).
func remove_building(layout: BuildingLayout, slot: int) -> void:
	_detach(slot, _anchor, _children)
	if _planned_toward_core.has(slot):
		_rebuild_planned(layout, _transmitters(layout))
	else:
		_detach(slot, _planned_anchor, _planned_children)
	_positions.erase(slot)
	version += 1


func _rebuild_planned(layout: BuildingLayout, relays: Array[int]) -> void:
	_planned_toward_core = _spread(relays)
	_planned_grid = _grid_of(_planned_toward_core)
	_planned_order = _order_of(_planned_toward_core)
	_planned_anchor = _anchors(layout, _planned_toward_core, _planned_grid, _planned_order)
	_planned_children = _children_of(_planned_toward_core, _planned_anchor)


# Every transmitter of [param layout], built or blueprint, in slot order.
static func _transmitters(layout: BuildingLayout) -> Array[int]:
	var result: Array[int] = []
	for slot: int in layout.slots():
		if layout.kind_of(slot) == BuildingCatalog.TRANSMITTER:
			result.append(slot)
	return result


# Hangs [param slot] off its nearest relay of [param grid] in reach, if any.
func _attach(slot: int, anchor: Dictionary[int, int], children: Dictionary[int, Array],
		grid: Dictionary[Vector2i, Array], order: Dictionary[int, int]) -> void:
	var relay: int = _nearest_in(_positions[slot], grid, order)
	if relay == NONE:
		return
	anchor[slot] = relay
	if not children.has(relay):
		children[relay] = []
	children[relay].append(slot)
	children[relay].sort()


static func _detach(slot: int, anchor: Dictionary[int, int], children: Dictionary[int, Array]) -> void:
	if not anchor.has(slot):
		return
	var relay: int = anchor[slot]
	anchor.erase(slot)
	if children.has(relay):
		children[relay].erase(slot)
		if children[relay].is_empty():
			children.erase(relay)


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


## The connected relays (the core first), nearest the core first: each relay comes after its
## parent_of.
func connected_relays() -> Array[int]:
	var result: Array[int] = []
	result.assign(_toward_core.keys())
	return result


## The connected relays within link_range of [param at] (in no particular order).
func relays_in_reach(at: Vector2) -> Array[int]:
	return _in_reach(at, _built_grid)


## Line segments to draw: each connected relay to its next relay toward the core, and each
## other linked building to its relay.
func links() -> Array[PackedVector2Array]:
	var result: Array[PackedVector2Array] = []
	for relay: int in _toward_core:
		if _toward_core[relay] != NONE:
			result.append(PackedVector2Array([_positions[relay], _positions[_toward_core[relay]]]))
	for slot: int in _anchor:
		if _anchor[slot] != slot:
			result.append(PackedVector2Array([_positions[slot], _positions[_anchor[slot]]]))
	return result
