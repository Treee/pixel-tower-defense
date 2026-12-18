class_name PlayerActions
extends Node
## Everything a player can change in a run, with the player's rules: build, sell, move,
## extractor modes, walls, stone marks, upgrades, overdrive and supply order. The build
## controller (mouse and keys), the bot and scenario tests all act through here, so a test
## checks the same rules the player plays by (2026-12-16). Handles no input and draws nothing.
##
## Every action that changes something emits [signal acted], a readable log of the run.

## An action changed the run: [param action] names it (build, sell, move, mode, wall, mark,
## upgrade, overdrive, supply_mode, connection), [param details] says what and where.
signal acted(action: StringName, details: Dictionary)
## A wall pixel was bought at [param cell] (main paints it into the world).
signal wall_painted(cell: Vector2i)
## Stone in [param cells] was marked for cutting ([param on]) or unmarked.
signal stone_marked(cells: Rect2i, on: bool)

## Rubble one wall pixel costs.
@export var wall_cost: int = 1
## Share of a building's placement cost given back when it is sold.
@export_range(0.0, 1.0) var sell_refund: float = 1.0

var _run_state: RunState
var _buildings: Buildings
var _world_size: int = 0
var _visibility: PackedByteArray = PackedByteArray()
var _masks: WorldMasks = null


## Hands down what the actions change: the run's wallet, the buildings and the world size.
func setup(run_state: RunState, buildings: Buildings, world_size: int) -> void:
	_run_state = run_state
	_buildings = buildings
	_world_size = world_size


## Takes the latest fog picture (see [signal GpuWorld.visibility_read]): until the first
## masks arrive, building needs sight, and walls always do.
func set_visibility(data: PackedByteArray) -> void:
	_visibility = data


## Hands down the world masks (main keeps them current from GpuWorld.masks_read): buildings
## may go into fog but not onto rock.
func set_masks(masks: WorldMasks) -> void:
	_masks = masks


# --- Placement rules ---------------------------------------------------------------------

## Whether a building may stand at [param at] (a cell center): spacing, core clearance and
## open ground. Costs and unlocks are checked by build.
func can_place(at: Vector2) -> bool:
	return _buildings.layout.can_place(at) and open_ground(at)


## Whether the buildings in [param slots] may all move by [param offset].
func can_move(slots: Array[int], offset: Vector2) -> bool:
	if slots.is_empty() or not _buildings.layout.can_move(slots, offset):
		return false
	for slot: int in slots:
		if not open_ground(_buildings.layout.position_of(slot) + offset):
			return false
	return true


## Why a building can't go at [param at] ("" when it can), ignoring the buildings in
## [param ignore] (the ones being moved). Agrees with can_place and can_move.
func refusal(at: Vector2, ignore: Array[int] = []) -> String:
	var layout: BuildingLayout = _buildings.layout
	if at.distance_to(layout.center) < layout.core_clearance:
		return "Too close to the core"
	if not layout.can_place(at, ignore):
		return "Too close to another building"
	if not open_ground(at):
		return "Rock in the way" if _masks != null and _masks.is_ready() else "Not in sight"
	return ""


## Open ground for a building's body: no rock under it, seen or not (sight is only needed
## while no masks have arrived yet).
func open_ground(at: Vector2) -> bool:
	if _masks == null or not _masks.is_ready():
		return is_visible(at)
	return not _masks.has(at, WorldMasks.BODY_ON_ROCK)


## True when the ground at [param at] is in sight (always true without fog data).
func is_visible(at: Vector2) -> bool:
	if _visibility.is_empty():
		return true
	var cell: Vector2i = Vector2i(at.floor())
	if cell.x < 0 or cell.y < 0 or cell.x >= _world_size or cell.y >= _world_size:
		return false
	return (_visibility[(cell.y * _world_size + cell.x) * 4] & 1) != 0


## Rubble selling [param slot] would give back now.
func refund_of(slot: int) -> int:
	return floori(_buildings.refund_of(slot) * sell_refund)


# --- Actions -----------------------------------------------------------------------------

## Buys a [param kind] blueprint at [param at] (snapped to its cell's center) if the kind is
## unlocked, the spot allows it and the rubble is there; an extractor starts in
## [param mode]. Returns its slot, or BuildingLayout.NO_BUILDING.
func build(at: Vector2, kind: int, mode: Buildings.ExtractorMode = Buildings.ExtractorMode.GATHER) -> int:
	at = at.floor() + Vector2(0.5, 0.5)
	if kind < 0 or kind >= BuildingCatalog.COSTS.size() or not _run_state.is_unlocked(kind) or not can_place(at):
		return BuildingLayout.NO_BUILDING
	var cost: int = _buildings.placement_cost(kind)
	var slot: int = _buildings.buy(at, kind)
	if slot == BuildingLayout.NO_BUILDING:
		return slot
	if kind == BuildingCatalog.EXTRACTOR:
		_buildings.set_mode(slot, mode)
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


## Sets an extractor's mode (other buildings ignore it).
func set_mode(slot: int, mode: Buildings.ExtractorMode) -> void:
	if _buildings.mode_of(slot) == mode:
		return
	_buildings.set_mode(slot, mode)
	acted.emit(&"mode", {"slot": slot, "mode": mode})


## Cycles an extractor's mode: Gather, Cut marked, Clear all.
func toggle_mode(slot: int) -> void:
	if _buildings.layout.has(slot) and _buildings.layout.kind_of(slot) == BuildingCatalog.EXTRACTOR:
		set_mode(slot, ((_buildings.mode_of(slot) + 1) % Buildings.ExtractorMode.size()) as Buildings.ExtractorMode)


## Buys a wall pixel at [param cell] if it is in sight and the rubble is there.
func paint_wall(cell: Vector2i) -> bool:
	if not is_visible(Vector2(cell) + Vector2(0.5, 0.5)) or not _run_state.spend(wall_cost, ResourceCatalog.RUBBLE, "Walls"):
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


func toggle_overdrive() -> void:
	_buildings.toggle_overdrive()
	acted.emit(&"overdrive", {"on": _buildings.overdrive})


## Flips a relay (Network.CORE or a built transmitter) between First come and Round robin.
func toggle_supply_mode(relay: int) -> void:
	_buildings.toggle_supply_mode(relay)
	acted.emit(&"supply_mode", {"relay": relay})


## Moves [param id] [param step] places in [param relay]'s connection order.
func move_connection(relay: int, id: int, step: int) -> void:
	_buildings.move_connection(relay, id, step)
	acted.emit(&"connection", {"relay": relay, "id": id, "step": step})
