class_name Network
extends RefCounted
## The power field (DESIGN.md "Power grid", user, 2026-12-23: power field, no connection rule):
## the core and every built transmitter are relays, and each powers whatever stands within its
## link range, wherever it stands. Nothing has to lead back to the core: a building has power
## when a working relay is in reach. The only rule about distance is placement: a new building
## goes where a planned relay (the core, or a transmitter built or blueprint) reaches, so a base
## still creeps outward one transmitter at a time.
##
## Pure data over a BuildingLayout, so it can be tested. Relays are bucketed by link_range cells
## so "the relays in reach" looks at the 3x3 cells round a point. rebuild() sorts them again (a
## building moved, a new link range); add_building / remove_building / relay_built / relay_lost
## change only what one placed, sold, finished or wrecked building touches.

## Relay id of the core (building slots are 0 and up).
const CORE: int = -2
const NONE: int = -1

## How far a relay reaches: to the buildings it powers, builds and repairs, and to where a new
## building may go.
var link_range: float = 24.0
var core_position: Vector2 = Vector2.ZERO
## Goes up by one whenever the relays change, so callers can tell their cached views went stale.
var version: int = 0

var _layout: BuildingLayout
# Relays bucketed by cell: built ones (the core and built transmitters), and planned ones (the
# core and every transmitter, built or blueprint).
var _built_grid: Dictionary[Vector2i, Array] = {}
var _planned_grid: Dictionary[Vector2i, Array] = {}


func _init(core_at: Vector2 = Vector2.ZERO, reach: float = 24.0) -> void:
	core_position = core_at
	link_range = reach
	_built_grid = {_cell_of(core_at): [CORE]}
	_planned_grid = {_cell_of(core_at): [CORE]}


## Sorts every relay of [param layout] into its buckets again.
func rebuild(layout: BuildingLayout) -> void:
	_layout = layout
	_built_grid = {_cell_of(core_position): [CORE]}
	_planned_grid = {_cell_of(core_position): [CORE]}
	for slot: int in layout.slots():
		if layout.kind_of(slot) == BuildingCatalog.TRANSMITTER:
			_insert(_planned_grid, slot)
			if layout.is_built(slot):
				_insert(_built_grid, slot)
	version += 1


## Adds [param slot], just placed in [param layout]: a transmitter becomes a planned relay (and
## a relay, if built); anything else changes nothing here.
func add_building(layout: BuildingLayout, slot: int) -> void:
	_layout = layout
	if layout.kind_of(slot) == BuildingCatalog.TRANSMITTER:
		_insert(_planned_grid, slot)
		if layout.is_built(slot):
			_insert(_built_grid, slot)
		version += 1


## The transmitter in [param slot] finished: it relays from now on. Touches only its own cell,
## so finishing thousands of transmitters stays cheap (a rebuild scans every building).
func relay_built(slot: int) -> void:
	_insert(_built_grid, slot)
	version += 1


## The transmitter in [param slot] was wrecked: it stays planned (a ruin is a blueprint) but no
## longer relays.
func relay_lost(slot: int) -> void:
	if _erase(_built_grid, slot):
		version += 1


## Takes out [param slot]. Call it before the layout forgets where the slot stood.
func remove_building(slot: int) -> void:
	var planned: bool = _erase(_planned_grid, slot)
	var built: bool = _erase(_built_grid, slot)
	if planned or built:
		version += 1


## The planned relay a new building at [param at] would hang off: the nearest one in reach, or
## NONE (then nothing may be placed there).
func planned_anchor_at(at: Vector2) -> int:
	return _nearest_in(at, _planned_grid, NONE)


## The nearest planned relay at any distance (to show how far off a building out of reach is).
func nearest_planned_relay(at: Vector2) -> int:
	var best: int = CORE
	var best_distance: float = core_position.distance_to(at)
	for cell: Vector2i in _planned_grid:
		for relay: int in _planned_grid[cell]:
			var distance: float = position_of(relay).distance_to(at)
			if distance < best_distance:
				best = relay
				best_distance = distance
	return best


## Whether [param slot] will have a relay in reach once every blueprint is built (a built
## transmitter always has: itself).
func is_planned_linked(slot: int) -> bool:
	if _is_built_relay(slot):
		return true
	return _nearest_in(position_of(slot), _planned_grid, slot) != NONE


## Whether [param id] is a planned relay: the core or any transmitter, built or blueprint.
func is_planned_relay(id: int) -> bool:
	return id == CORE or (_has(id) and _layout.kind_of(id) == BuildingCatalog.TRANSMITTER)


## Where relay or building [param id] stands (the core for CORE).
func position_of(id: int) -> Vector2:
	return _layout.position_of(id) if id != CORE and _has(id) else core_position


## Whether [param slot] has a relay in reach now (a built transmitter: itself).
func is_linked(slot: int) -> bool:
	return relay_of(slot) != NONE


## Whether [param id] is a relay now: the core or a built transmitter.
func is_relay(id: int) -> bool:
	return id == CORE or _is_built_relay(id)


## The relay [param slot] hangs off: itself for a built transmitter, else the nearest relay in
## reach, or NONE.
func relay_of(slot: int) -> int:
	if _is_built_relay(slot):
		return slot
	return _nearest_in(position_of(slot), _built_grid, slot)


## Whether relay [param relay] (built or blueprint) could move without leaving anything out of
## reach: every other building in its reach has another planned relay in reach too (a built
## transmitter needs none).
func carries_nothing(relay: int) -> bool:
	if relay == CORE or _layout == null:
		return false
	var at: Vector2 = position_of(relay)
	var near: Rect2 = Rect2(at - Vector2(link_range, link_range), Vector2(link_range, link_range) * 2.0).grow(1.0)
	for slot: int in _layout.slots_in_rect(near):
		if slot == relay or _is_built_relay(slot) or position_of(slot).distance_to(at) > link_range:
			continue
		var covered: bool = false
		for other: int in _in_reach(position_of(slot), _planned_grid):
			if other != relay and other != slot:
				covered = true
				break
		if not covered:
			return false
	return true


## Every relay now: the core first, then the built transmitters.
func relays() -> Array[int]:
	var result: Array[int] = [CORE]
	for cell: Vector2i in _built_grid:
		for relay: int in _built_grid[cell]:
			if relay != CORE:
				result.append(relay)
	return result


## The relays within link_range of [param at] (in no particular order).
func relays_in_reach(at: Vector2) -> Array[int]:
	return _in_reach(at, _built_grid)


func _is_built_relay(slot: int) -> bool:
	return slot != CORE and _has(slot) and _layout.kind_of(slot) == BuildingCatalog.TRANSMITTER \
		and _layout.is_built(slot)


func _has(slot: int) -> bool:
	return _layout != null and _layout.has(slot)


func _cell_of(at: Vector2) -> Vector2i:
	return Vector2i(floori(at.x / link_range), floori(at.y / link_range))


func _insert(grid: Dictionary[Vector2i, Array], slot: int) -> void:
	var cell: Vector2i = _cell_of(position_of(slot))
	if not grid.has(cell):
		grid[cell] = []
	if not grid[cell].has(slot):
		grid[cell].append(slot)


# Takes [param slot] out of [param grid]; returns whether it was there.
func _erase(grid: Dictionary[Vector2i, Array], slot: int) -> bool:
	var cell: Vector2i = _cell_of(position_of(slot))
	if not grid.has(cell) or not grid[cell].has(slot):
		return false
	grid[cell].erase(slot)
	if grid[cell].is_empty():
		grid.erase(cell)
	return true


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
				if position_of(relay).distance_to(at) <= link_range:
					result.append(relay)
	return result


# The nearest relay of [param grid] within link_range of [param at], other than [param skip]
# (ties: the lower id, so the core first), or NONE.
func _nearest_in(at: Vector2, grid: Dictionary[Vector2i, Array], skip: int) -> int:
	var best: int = NONE
	var best_distance: float = INF
	for relay: int in _in_reach(at, grid):
		if relay == skip:
			continue
		var distance: float = position_of(relay).distance_to(at)
		if distance < best_distance or (distance == best_distance and relay < best):
			best = relay
			best_distance = distance
	return best
