class_name PlayerActions
extends Node
## Everything a player can change in a run, with the player's rules: build, sell, move,
## walls, stone marks, upgrades, overdrive and supply order. The build
## controller (mouse and keys), the bot and scenario tests all act through here, so a test
## checks the same rules the player plays by (2026-12-16). Handles no input and draws nothing.
##
## Every action that changes something emits [signal acted], a readable log of the run.

## An action changed the run: [param action] names it (build, sell, move, wall, mark,
## upgrade, tech, overdrive, refinery_element), [param details] says what and where.
signal acted(action: StringName, details: Dictionary)
## A wall pixel was bought at [param cell] (main paints it into the world).
signal wall_painted(cell: Vector2i)
## Stone in [param cells] was marked for cutting ([param on]) or unmarked.
signal stone_marked(cells: Rect2i, on: bool)

## Rubble one wall pixel costs.
@export var wall_cost: int = 1
## Share of a building's placement cost given back when it is sold.
@export_range(0.0, 1.0) var sell_refund: float = 1.0

## How far from a vent's middle, in px on each axis, an extractor still snaps onto it (see snap).
const VENT_SNAP: int = 4

var _run_state: RunState
var _lifetime: LifetimeProgress = null
var _buildings: Buildings
var _world_size: int = 0
var _visibility: PackedByteArray = PackedByteArray()
var _masks: WorldMasks = null
## Undiscovered ground is black (Main.set_undiscovered_black): refusals say nothing about it.
var undiscovered_black: bool = false


## Hands down what the actions change: the run's wallet, the buildings and the world size.
func setup(run_state: RunState, buildings: Buildings, world_size: int) -> void:
	_run_state = run_state
	_buildings = buildings
	_world_size = world_size


## Hands down the player's lifetime progress, for the tech tree (none in tests and tools).
func set_lifetime(lifetime: LifetimeProgress) -> void:
	_lifetime = lifetime


## Takes the latest fog picture (see [signal GpuWorld.visibility_read]): buildings and walls may
## only go where it shows the ground in sight.
func set_visibility(data: PackedByteArray) -> void:
	_visibility = data


## Hands down the world masks (main keeps them current from GpuWorld.masks_read): buildings
## may not stand on rock.
func set_masks(masks: WorldMasks) -> void:
	_masks = masks


# --- Placement rules ---------------------------------------------------------------------

## Whether a building may stand at [param at] (a cell center): spacing, core clearance,
## open ground and sight (user, 2026-12-28: build anywhere you can see). Costs and unlocks are checked by build.
## An extractor ([param kind]) goes on a vent and nowhere else, every other kind anywhere but there.
func can_place(at: Vector2, kind: int = -1) -> bool:
	return _buildings.layout.can_place(at) and open_ground(at, kind) and is_visible(at)


## Whether the buildings in [param slots] may all move by [param offset].
func can_move(slots: Array[int], offset: Vector2) -> bool:
	if slots.is_empty() or not _buildings.layout.can_move(slots, offset):
		return false
	for slot: int in slots:
		var to: Vector2 = _buildings.layout.position_of(slot) + offset
		if not open_ground(to, _buildings.layout.kind_of(slot)) or not is_visible(to):
			return false
	return true


## Why a building (of [param kind]) can't go at [param at] ("" when it can), ignoring the buildings in
## [param ignore] (the ones being moved). Agrees with can_place and can_move.
func refusal(at: Vector2, ignore: Array[int] = [], kind: int = -1) -> String:
	if is_hidden(at): # Before anything else, so no other reason tells what is there.
		return "Undiscovered ground"
	var layout: BuildingLayout = _buildings.layout
	if ignore.is_empty() and layout.is_full():
		return "Building limit reached (%d)" % layout.max_slots
	if at.distance_to(layout.center) < layout.core_clearance:
		return "Too close to the core"
	if not layout.can_place(at, ignore):
		return "Too close to another building"
	if kind == BuildingCatalog.EXTRACTOR:
		if not is_visible(at): # First: out of sight, that is what's in the way, vent or not.
			return "Not in sight"
		return "" if open_ground(at, kind) else "Only goes on a gas vent"
	if _masks != null and _masks.is_ready() and not _masks.has(at, WorldMasks.BODY_ON_ROCK) \
			and _masks.has(at, WorldMasks.BODY_ON_VENT):
		return "Only an extractor goes on a vent"
	if not open_ground(at):
		return "Rock in the way" if _masks != null and _masks.is_ready() else "Not in sight"
	if not is_visible(at):
		return "Not in sight"
	return ""


## Open ground for a building's body: no rock or vent under it, seen or not (while no masks have
## arrived yet, ground in sight). For an extractor ([param kind]): the middle of an open vent.
func open_ground(at: Vector2, kind: int = -1) -> bool:
	if kind == BuildingCatalog.EXTRACTOR:
		return vent_gas(at) != VentSpot.NONE and not _masks.has(at, WorldMasks.BODY_ON_ROCK)
	if _masks == null or not _masks.is_ready():
		return is_visible(at)
	return not _masks.has(at, WorldMasks.BLOCKS_BUILDING)


## The gas (VentSpot.Gas) of the vent whose middle is at [param at], or VentSpot.NONE.
func vent_gas(at: Vector2) -> int:
	return _masks.vent_gas(at) if _masks != null else VentSpot.NONE


## Where a [param kind] aimed at [param at] would go: an extractor snaps onto a vent in sight within
## VENT_SNAP px, everything else stays put.
func snap(at: Vector2, kind: int) -> Vector2:
	if kind != BuildingCatalog.EXTRACTOR or _masks == null or not _masks.is_ready():
		return at
	var vent: Vector2 = _masks.vent_near(at, VENT_SNAP)
	return vent if vent != Vector2.INF and is_visible(vent) else at


## True when the ground at [param at] is in sight (always true without fog data).
func is_visible(at: Vector2) -> bool:
	if _visibility.is_empty():
		return true
	var cell: Vector2i = Vector2i(at.floor())
	if cell.x < 0 or cell.y < 0 or cell.x >= _world_size or cell.y >= _world_size:
		return false
	return (_visibility[(cell.y * _world_size + cell.x) * 4] & 1) != 0


## True when [param at] was never in sight and undiscovered ground is black: the UI may say
## nothing about it (#50). The masks are up to a second old, so it can lag that much behind.
func is_hidden(at: Vector2) -> bool:
	if not undiscovered_black or is_visible(at):
		return false
	return _masks == null or not _masks.is_ready() or not _masks.has(at, WorldMasks.EXPLORED)


## Rubble selling [param slot] would give back now.
func refund_of(slot: int) -> int:
	return floori(_buildings.refund_of(slot) * sell_refund)


# --- Actions -----------------------------------------------------------------------------

## Buys a [param kind] blueprint at [param at] (snapped to its cell's center) if the kind is
## unlocked, the spot allows it and the rubble is there. Returns its slot, or
## BuildingLayout.NO_BUILDING.
func build(at: Vector2, kind: int) -> int:
	at = at.floor() + Vector2(0.5, 0.5)
	if kind < 0 or kind >= BuildingCatalog.COSTS.size() or not _run_state.is_unlocked(kind) or not can_place(at, kind):
		return BuildingLayout.NO_BUILDING
	var cost: int = _buildings.placement_cost(kind)
	var slot: int = _buildings.buy(at, kind)
	if slot == BuildingLayout.NO_BUILDING:
		return slot
	acted.emit(&"build", {"slot": slot, "kind": kind, "at": at, "cost": cost})
	return slot


## Sells the buildings in [param slots]; returns the rubble given back.
func sell(slots: Array[int]) -> int:
	var total: int = 0
	for slot: int in slots:
		if not _buildings.layout.has(slot):
			continue
		var kind: int = _buildings.layout.kind_of(slot)
		var refund: int = floori(_buildings.sell(slot) * sell_refund)
		_run_state.add(ResourceCatalog.RUBBLE, refund, "Selling")
		total += refund
		acted.emit(&"sell", {"slot": slot, "kind": kind, "refund": refund})
	return total


## Moves the buildings in [param slots] by [param offset] if they may all go there (moves are
## free); returns whether they moved.
func move(slots: Array[int], offset: Vector2) -> bool:
	if offset == Vector2.ZERO or not can_move(slots, offset):
		return false
	_buildings.move(slots, offset)
	acted.emit(&"move", {"slots": slots.duplicate(), "offset": offset})
	return true


## Buys a wall pixel at [param cell] if it is in sight, not on a vent, and the rubble is there.
func paint_wall(cell: Vector2i) -> bool:
	var at: Vector2 = Vector2(cell) + Vector2(0.5, 0.5)
	if _masks != null and _masks.is_ready() and _masks.has(at, WorldMasks.VENT):
		return false
	if not is_visible(at) or not _run_state.spend(wall_cost, ResourceCatalog.RUBBLE, "Walls"):
		return false
	wall_painted.emit(cell)
	acted.emit(&"wall", {"cell": cell})
	return true


## Marks the stone in [param cells] for cutting ([param on]) or clears the marks.
func mark_stone(cells: Rect2i, on: bool) -> void:
	stone_marked.emit(cells, on)
	acted.emit(&"mark", {"cells": cells, "on": on})


## Buys the next level of upgrade [param track] if possible; returns whether it did.
func buy_upgrade(track: int) -> bool:
	if not _run_state.buy_upgrade(track):
		return false
	acted.emit(&"upgrade", {"track": track, "level": _run_state.upgrade_level(track)})
	return true


## Buys the next level of tech [param track] with tech points if possible; returns whether it did.
func buy_tech(track: TechCatalog.Track) -> bool:
	if _lifetime == null or not _lifetime.buy_tech(track):
		return false
	acted.emit(&"tech", {"track": track, "level": _lifetime.tech_level(track)})
	return true


func toggle_overdrive() -> void:
	_buildings.toggle_overdrive()
	acted.emit(&"overdrive", {"on": _buildings.overdrive})


## Sets the element the refinery in [param slot] makes (one of ElementCatalog.AMMO).
func set_refinery_element(slot: int, element: int) -> void:
	if _buildings.set_refinery_element(slot, element):
		acted.emit(&"refinery_element", {"slot": slot, "element": element})
