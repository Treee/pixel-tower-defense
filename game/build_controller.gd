class_name BuildController
extends Node2D
## Turns the player's mouse and tool input into buildings and walls. With a building tool
## picked, left click places a blueprint (the network then builds it) and a drag fills the
## dragged area with them. With no tool (right click or Esc drops it) the mouse selects
## buildings: click one, shift-click or shift-drag to add more, or drag a box; drag a selected
## building to move the whole selection (or Relocate it: it follows the mouse until a click
## puts it down); with one building selected, a drag from open ground fills the area with
## copies of it; Sell refunds them. With the Mark tool, a drag marks the
## stone and ore in a rectangle for turrets to dig, and a right drag clears marks.
## Holding the right button instead of clicking it only shows the cursor tooltip (CursorTooltip).
## Draws ghosts (with the link each would get), selection outlines and the drag box; the reach
## preview (what a turret could hit from here) is drawn by the world. The changes themselves
## (and the placement rules) go through PlayerActions.

## The selected tool changed: TOOL_NONE, a BuildingCatalog kind, TOOL_WALL or TOOL_MARK.
signal tool_changed(tool: int)
## The selection changed: the selected slots ([Network.CORE] when the core was clicked, empty
## when nothing is selected); [param refund] is what selling them would return.
signal selection_changed(slots: Array[int], refund: int)
## The building under the mouse changed (with no tool picked): a slot, Network.CORE, or
## BuildingLayout.NO_BUILDING.
signal hover_changed(slot: int)
## What placing (or relocating) right now would do, for the cursor tooltip: see
## [method placement_preview]. Empty when no placement is in progress.
signal placement_changed(preview: Dictionary)
## The building whose reach should be previewed changed: a ghost under the mouse, or the
## single selected building. [param kind] is -1 when there is nothing to preview.
signal preview_changed(at: Vector2, kind: int)
## A plain click on open ground with no tool (no building there, no drag): main checks for an
## enemy under it to open its card.
signal ground_clicked(at: Vector2)

## The right button held this long (real milliseconds) shows the cursor tooltip; let go sooner,
## it is a click and cancels.
const INSPECT_HOLD_MSEC: int = 120

const TOOL_NONE: int = -1
const TOOL_WALL: int = 100
const TOOL_MARK: int = 101
## Every tool, in key and tool-bar order: keys 1–9 and 0 (the refinery) pick the first ten, the
## rest start on the quickbar's second row (QuickbarLayout).
const TOOL_ORDER: Array[int] = [
	BuildingCatalog.GUN, BuildingCatalog.RAIL, BuildingCatalog.MORTAR, BuildingCatalog.PULSE,
	TOOL_WALL, BuildingCatalog.TRANSMITTER, BuildingCatalog.GENERATOR, TOOL_MARK, BuildingCatalog.FLAME,
	BuildingCatalog.REFINERY, BuildingCatalog.EXTRACTOR,
]
## The number-key actions 1-9, 0: each picks the tool in that slot of the quickbar's active row
## (slot_tools; by default TOOL_ORDER).
const TOOL_ACTIONS: Array[StringName] = [
	&"quickbar_1", &"quickbar_2", &"quickbar_3", &"quickbar_4", &"quickbar_5", &"quickbar_6",
	&"quickbar_7", &"quickbar_8", &"quickbar_9", &"quickbar_10",
]


## The number key of the tool at [param index] in TOOL_ORDER (the tenth is 0).
static func key_of(index: int) -> int:
	return (index + 1) % 10
const SELECT_COLOR: Color = Color(1.0, 1.0, 1.0, 0.9)
const INVALID_COLOR: Color = Color(1.0, 0.25, 0.2)
## Ghost link lines: to a built relay (speeds up building at once), to a blueprint transmitter
## (once that is built), and to the buildings only a ghost transmitter would speed up.
const LINK_NOW_COLOR: Color = Color(0.55, 1.0, 0.6, 0.85)
const LINK_LATER_COLOR: Color = Color(0.55, 1.0, 0.6, 0.6)
const PICKUP_COLOR: Color = Color(0.7, 0.9, 1.0, 0.6)
## Drags shorter than this (world pixels) from open ground count as a click (deselect), not a fill.
const MIN_FILL_DRAG: float = 2.0
## A sleeping den's wake circle near a ghost (violet, like the den's twinkle), and the same
## circle when a ghost stands inside it (placing there wakes the den).
const DEN_WAKE_COLOR: Color = Color(0.95, 0.7, 1.0, 0.5)
const DEN_WAKES_COLOR: Color = Color(1.0, 0.3, 0.25, 0.85)
const MARK_COLOR: Color = Color(1.0, 0.62, 0.2)
const UNMARK_COLOR: Color = Color(0.8, 0.85, 0.9)

enum Drag { NONE, BOX, MOVE, FILL, MARK }
enum Link { NOW, LATER, NONE }

## Distance between copies in a fill drag.
@export var fill_step: float = 6.0
## A fill drag places at most this many blueprints.
@export var max_fill: int = 200
## A sleeping den's wake circle shows while a ghost is within its wake radius plus this
## (world pixels), so the edge is visible before the ghost reaches it.
@export var den_show_margin: float = 30.0

## Seconds between wall paint strokes while the button is held.
@export var wall_interval: float = 0.05
## Clicking within this many world pixels of the core's center selects the core.
@export var core_click_radius: float = 5.0

var enabled: bool = true
var tool: int = TOOL_NONE
## The tool each number key picks (see set_slot_tools).
var slot_tools: Array[int] = TOOL_ORDER.duplicate()

var _run_state: RunState
var _buildings: Buildings
var _actions: PlayerActions
var _selected: Array[int] = []
var _drag: Drag = Drag.NONE
var _drag_start: Vector2 = Vector2.ZERO
# What a fill drag places: a building kind.
var _fill_kind: int = -1
var _wall_cooldown: float = 0.0
# When the right button went down on the world (Time.get_ticks_msec); -1 = it is up.
var _cancel_pressed_msec: int = -1
# A Mark drag marks (true, left button) or clears marks (false, right button).
var _mark_on: bool = true
# Mouse position in viewport pixels, from the last mouse event.
var _mouse_screen: Vector2 = Vector2.ZERO
# The selection was picked up with Relocate: a MOVE drag with no button held, put down by the
# next click.
var _relocating: bool = false
var _hovered: int = BuildingLayout.NO_BUILDING
var _placement: Dictionary = {}
var _preview_at: Vector2 = Vector2.ZERO
var _preview_kind: int = -1
var _world_size: int = 0
# Sleeping dens (main, once a second) and how close a building may come before one wakes.
var _dens: Array[Vector2] = []
var _den_wake_radius: float = 0.0


## Whether a right button pressed at [param pressed_msec] (Time.get_ticks_msec, -1 = not pressed)
## has been down long enough to count as a hold (show the tooltip) instead of a click (cancel).
static func is_inspect_hold(pressed_msec: int) -> bool:
	return pressed_msec >= 0 and Time.get_ticks_msec() - pressed_msec >= INSPECT_HOLD_MSEC


## Hands down what the controller needs: the run's wallet, the buildings it shows, the
## actions it changes them through and the world size.
func setup(run_state: RunState, buildings: Buildings, actions: PlayerActions, world_size: int) -> void:
	_run_state = run_state
	_buildings = buildings
	_actions = actions
	_world_size = world_size


## The sleeping dens and their wake radius (main, once a second from DenDirector): ghosts
## near one show its wake circle.
func set_dens(positions: Array[Vector2], wake_radius: float) -> void:
	_dens = positions
	_den_wake_radius = wake_radius


## The quickbar's active row (Quickbar.layout_changed): the tool each number key picks, by
## slot; TOOL_NONE for an empty slot.
func set_slot_tools(tools: Array[int]) -> void:
	slot_tools = tools.duplicate()


## Pipette: picks the hovered building's tool (nothing under the mouse drops the tool).
func pipette() -> void:
	if get_viewport().gui_get_hovered_control() != null:
		return
	var slot: int = _buildings.layout.slot_at(_mouse_world())
	select_tool(_buildings.layout.kind_of(slot) if slot != BuildingLayout.NO_BUILDING else TOOL_NONE)


## Picks a tool (a BuildingCatalog kind, TOOL_WALL or TOOL_NONE); turrets that aren't
## unlocked yet are refused.
func select_tool(new_tool: int) -> void:
	if new_tool == tool:
		return
	if new_tool >= 0 and new_tool < BuildingCatalog.COSTS.size() and not _run_state.is_unlocked(new_tool):
		return
	tool = new_tool
	_drag = Drag.NONE
	if tool != TOOL_NONE:
		_set_selection([])
	tool_changed.emit(tool)


func sell_selected() -> void:
	_actions.sell(_selected)
	_set_selection([])


func _input(event: InputEvent) -> void:
	var mouse: InputEventMouse = event as InputEventMouse
	if mouse != null:
		_mouse_screen = mouse.position # Only noted here; the event goes on as usual.


func _unhandled_input(event: InputEvent) -> void:
	if not enabled:
		return
	for i: int in TOOL_ACTIONS.size():
		if event.is_action_pressed(TOOL_ACTIONS[i]):
			if i < slot_tools.size() and slot_tools[i] != TOOL_NONE:
				select_tool(slot_tools[i])
			return
	if event.is_action_pressed(&"pipette"):
		pipette()
		return
	# A right click cancels when it is let go, since a hold shows the tooltip; Esc cancels at once.
	var right_button: bool = event is InputEventMouseButton
	var was_hold: bool = false
	var was_click: bool = false
	if right_button and event.is_action_pressed("cancel"):
		_cancel_pressed_msec = Time.get_ticks_msec()
	elif right_button and event.is_action_released("cancel"):
		was_hold = is_inspect_hold(_cancel_pressed_msec)
		was_click = _cancel_pressed_msec >= 0 and not was_hold
		_cancel_pressed_msec = -1
	if not right_button and event.is_action_pressed("cancel") and _can_cancel():
		get_viewport().set_input_as_handled() # Or Main would open the pause menu as well.
	if tool == TOOL_MARK and _drag == Drag.NONE and event.is_action_pressed("cancel"):
		_begin_mark(false) # A right drag clears marks; released in place it drops the tool.
	elif tool == TOOL_MARK and _drag == Drag.MARK and not _mark_on and event.is_action_released("cancel"):
		if _mouse_world().distance_to(_drag_start) < MIN_FILL_DRAG:
			_drag = Drag.NONE
			if not was_hold:
				select_tool(TOOL_NONE)
		else:
			_end_drag(_mouse_world())
	elif was_click or (not right_button and event.is_action_pressed("cancel")):
		if _drag != Drag.NONE:
			_drag = Drag.NONE
			_relocating = false
		elif tool != TOOL_NONE:
			select_tool(TOOL_NONE)
		else:
			_set_selection([])
	elif event.is_action_pressed("sell") and tool == TOOL_NONE:
		sell_selected()
	elif event.is_action_pressed("place"):
		if _relocating:
			_end_drag(_mouse_world()) # Puts the picked-up selection down.
		elif tool == TOOL_NONE:
			_begin_drag(_mouse_world())
		elif tool == TOOL_MARK:
			_begin_mark(true)
		elif tool != TOOL_WALL and tool < BuildingCatalog.COSTS.size():
			_begin_fill(tool)
	elif event.is_action_released("place") and _drag != Drag.NONE and not (_drag == Drag.MARK and not _mark_on):
		_end_drag(_mouse_world())


# Whether Esc has something to cancel here: a drag, a tool or a selection.
func _can_cancel() -> bool:
	return _drag != Drag.NONE or _relocating or tool != TOOL_NONE or not _selected.is_empty()


func _process(delta: float) -> void:
	var cost_start: int = Time.get_ticks_usec()
	queue_redraw()
	_update_preview()
	_update_hover()
	var placement: Dictionary = placement_preview() if enabled else {}
	if placement != _placement:
		_placement = placement
		placement_changed.emit(placement)
	if not enabled:
		FrameCosts.add(&"build_controller", cost_start)
		return
	_wall_cooldown -= delta
	var drawing_wall: bool = tool == TOOL_WALL and Input.is_action_pressed("place")
	if drawing_wall and _wall_cooldown <= 0.0 and get_viewport().gui_get_hovered_control() == null:
		_wall_cooldown = wall_interval
		_actions.paint_wall(Vector2i(_mouse_world().floor()))
	FrameCosts.add(&"build_controller", cost_start)


func _draw() -> void:
	if not enabled:
		return
	if _drag == Drag.FILL:
		if tool == TOOL_NONE:
			_draw_selection()
		_draw_placements(_fill_cells(_mouse_cell_center()), _fill_kind)
	elif _drag == Drag.MARK:
		var rect: Rect2 = Rect2(mark_cells(_drag_start, _mouse_world(), _world_size))
		var color: Color = MARK_COLOR if _mark_on else UNMARK_COLOR
		draw_rect(rect, Color(color, 0.12))
		draw_rect(rect, Color(color, 0.8), false, 0.25)
	elif tool == TOOL_NONE:
		_draw_selection()
	elif tool == TOOL_MARK:
		draw_rect(Rect2(_mouse_world().floor(), Vector2.ONE), Color(MARK_COLOR, 0.8), false, 0.2)
	elif tool != TOOL_WALL:
		_draw_placements(PackedVector2Array([_ghost_cell(tool)]), tool)


# Ghosts of [param kind] at [param cells], each with the link it would get.
func _draw_placements(cells: PackedVector2Array, kind: int) -> void:
	var placeable: Array[bool] = _placeable(cells, kind)
	var wakers: PackedVector2Array = PackedVector2Array()
	for i: int in cells.size():
		if placeable[i]:
			wakers.append(cells[i])
	_draw_den_circles(cells, wakers)
	var links: Array[Dictionary] = _plan_links(cells, kind)
	for i: int in cells.size():
		var at: Vector2 = cells[i]
		var link: Dictionary = links[i]
		match link["state"]:
			Link.NOW:
				draw_line(at, link["to"], LINK_NOW_COLOR, 0.3)
			Link.LATER:
				draw_dashed_line(at, link["to"], LINK_LATER_COLOR, 0.3, 1.0)
	if kind == BuildingCatalog.TRANSMITTER:
		_draw_pickups(cells)
	if kind == BuildingCatalog.REFINERY:
		for at: Vector2 in cells:
			_draw_aura(at, BuildingCatalog.REFINERY_ELEMENT)
	for i: int in cells.size():
		_draw_ghost(cells[i], BuildingCatalog.COLORS[kind] if placeable[i] else INVALID_COLOR)


# A refinery's aura around [param at], in [param element]'s color: the turrets inside it fire it.
func _draw_aura(at: Vector2, element: int) -> void:
	var color: Color = ElementCatalog.AMMO_COLORS[element]
	draw_circle(at, BuildingCatalog.REFINERY_AURA, Color(color, 0.08))
	draw_arc(at, BuildingCatalog.REFINERY_AURA, 0.0, TAU, 48, Color(color, 0.6), 0.3)


# Dashed lines from ghost transmitters to the buildings no relay helps yet (not even once
# blueprints are built) and that they would speed up.
func _draw_pickups(cells: PackedVector2Array) -> void:
	var network: Network = _buildings.network
	var reach: Vector2 = Vector2.ONE * network.link_range
	var seen: Dictionary[int, bool] = {} # Each building gets one line, from the first ghost in reach.
	for at: Vector2 in cells:
		# Grown a little: a rect leaves out points on its far edges.
		for slot: int in _buildings.layout.slots_in_rect(Rect2(at - reach, reach * 2.0).grow(1.0)):
			var pos: Vector2 = _buildings.layout.position_of(slot)
			if seen.has(slot) or pos.distance_to(at) > network.link_range:
				continue
			seen[slot] = true
			if not network.is_planned_linked(slot):
				draw_dashed_line(at, pos, PICKUP_COLOR, 0.3, 1.0)


# For each ghost in [param cells]: the nearest relay that would speed up its building ("to") and
# whether it does so now, once blueprints are built, or there is none in reach (no "to"). Ghost transmitters earlier in the list relay for later ones (a fill drag of them
# makes a chain).
func _plan_links(cells: PackedVector2Array, kind: int) -> Array[Dictionary]:
	var network: Network = _buildings.network
	var reach: float = network.link_range
	var chained: PackedVector2Array = PackedVector2Array()
	var result: Array[Dictionary] = []
	for at: Vector2 in cells:
		var link: Dictionary = {"state": Link.NONE}
		var relay: int = network.planned_anchor_at(at)
		var best: float = INF
		if relay != Network.NONE:
			link["to"] = network.position_of(relay)
			link["state"] = Link.NOW if network.is_relay(relay) else Link.LATER
			best = at.distance_to(link["to"])
		for other: Vector2 in chained:
			if at.distance_to(other) <= reach and at.distance_to(other) < best:
				link = {"to": other, "state": Link.LATER}
				best = at.distance_to(other)
		if kind == BuildingCatalog.TRANSMITTER:
			chained.append(at)
		result.append(link)
	return result


func _draw_selection() -> void:
	var layout: BuildingLayout = _buildings.layout
	var mouse: Vector2 = _mouse_world()
	var hovered: int = layout.slot_at(mouse)
	if hovered != BuildingLayout.NO_BUILDING and not _selected.has(hovered):
		_draw_outline(layout.position_of(hovered), Color(SELECT_COLOR, 0.4))
	var shown: Array[int] = _selected.duplicate()
	if hovered != BuildingLayout.NO_BUILDING:
		shown.append(hovered)
	for slot: int in shown:
		if layout.has(slot) and layout.kind_of(slot) == BuildingCatalog.REFINERY:
			_draw_aura(layout.position_of(slot), _buildings.element_of(slot))
	var offset: Vector2 = _move_offset(mouse)
	var move_valid: bool = _can_move(offset)
	if _drag == Drag.MOVE and offset != Vector2.ZERO:
		var moved: PackedVector2Array = PackedVector2Array()
		for slot: int in _selected:
			moved.append(layout.position_of(slot) + offset)
		_draw_den_circles(moved, moved if move_valid else PackedVector2Array())
	for slot: int in _selected:
		var at: Vector2 = layout.position_of(slot)
		_draw_outline(at, SELECT_COLOR)
		if _drag == Drag.MOVE and offset != Vector2.ZERO:
			var kind: int = layout.kind_of(slot)
			_draw_ghost(at + offset, BuildingCatalog.COLORS[kind] if move_valid else INVALID_COLOR)
	if _drag == Drag.BOX:
		var box: Rect2 = Rect2(_drag_start, mouse - _drag_start).abs()
		draw_rect(box, Color(SELECT_COLOR, 0.08))
		draw_rect(box, Color(SELECT_COLOR, 0.6), false, 0.25)


# The wake circles of sleeping dens near the ghosts at [param cells]: red where one of
# [param wakers] (the ghosts that would really be built) stands inside one, violet otherwise.
func _draw_den_circles(cells: PackedVector2Array, wakers: PackedVector2Array) -> void:
	var circles: Dictionary[Vector2, bool] = den_circles(_dens, cells, _den_wake_radius, den_show_margin)
	var woken: Dictionary[Vector2, bool] = den_circles(_dens, wakers, _den_wake_radius, 0.0)
	for den: Vector2 in circles:
		var wakes: bool = woken.has(den)
		var color: Color = DEN_WAKES_COLOR if wakes else DEN_WAKE_COLOR
		if wakes:
			draw_circle(den, _den_wake_radius, Color(color, 0.08))
		draw_arc(den, _den_wake_radius, 0.0, TAU, 64, color, 0.4)


## Which sleeping [param dens] to show a wake circle for: those within [param wake_radius] +
## [param margin] of any of [param cells], each mapped to whether a cell is inside its wake
## radius (placing there would wake it).
static func den_circles(dens: Array[Vector2], cells: PackedVector2Array, wake_radius: float,
		margin: float) -> Dictionary[Vector2, bool]:
	var result: Dictionary[Vector2, bool] = {}
	if wake_radius <= 0.0:
		return result
	for den: Vector2 in dens:
		for at: Vector2 in cells:
			var distance: float = den.distance_to(at)
			if distance <= wake_radius:
				result[den] = true
				break
			if distance <= wake_radius + margin:
				result[den] = false
	return result


func _draw_ghost(at: Vector2, color: Color) -> void:
	var half: float = BuildingLayout.BODY * 0.5
	draw_rect(Rect2(at - Vector2(half, half), Vector2(BuildingLayout.BODY, BuildingLayout.BODY)), Color(color, 0.7))


func _draw_outline(at: Vector2, color: Color) -> void:
	var half: float = BuildingLayout.BODY * 0.5 + 0.5
	draw_rect(Rect2(at - Vector2(half, half), Vector2(half, half) * 2.0), color, false, 0.3)


func _begin_drag(at: Vector2) -> void:
	var adding: bool = Input.is_action_pressed("select_add")
	var clicked: int = _buildings.layout.slot_at(at)
	if clicked == BuildingLayout.NO_BUILDING and at.distance_to(_buildings.network.core_position) <= core_click_radius:
		_set_selection([])
		selection_changed.emit([Network.CORE], 0) # The core has an inspector too (supply, overdrive).
		return
	if clicked == BuildingLayout.NO_BUILDING and not adding and _selected.size() == 1:
		# One building selected: dragging from open ground fills the area with copies of it
		# (a short drag is a plain click and deselects, see _end_drag).
		var template: int = _selected[0]
		_begin_fill(_buildings.layout.kind_of(template))
		return
	if clicked == BuildingLayout.NO_BUILDING:
		_drag = Drag.BOX
		_drag_start = at
		if not adding:
			_set_selection([])
		return
	if adding:
		var selection: Array[int] = _selected.duplicate()
		if selection.has(clicked):
			selection.erase(clicked)
		else:
			selection.append(clicked)
		_set_selection(selection)
		return
	if not _selected.has(clicked):
		_set_selection([clicked])
	_drag = Drag.MOVE
	_drag_start = _buildings.layout.position_of(clicked)


func _end_drag(at: Vector2) -> void:
	match _drag:
		Drag.BOX:
			if at.distance_to(_drag_start) < MIN_FILL_DRAG:
				ground_clicked.emit(at)
			var selection: Array[int] = _selected.duplicate()
			for slot: int in _buildings.layout.slots_in_rect(Rect2(_drag_start, at - _drag_start)):
				if not selection.has(slot):
					selection.append(slot)
			_set_selection(selection)
		Drag.MOVE:
			var offset: Vector2 = _move_offset(at)
			_actions.move(_selected, offset)
		Drag.MARK:
			_actions.mark_stone(mark_cells(_drag_start, at, _world_size), _mark_on)
		Drag.FILL:
			if tool == TOOL_NONE and at.distance_to(_drag_start) < MIN_FILL_DRAG:
				_set_selection([]) # A click on open ground, not a drag.
				ground_clicked.emit(at)
			else:
				_place_fill(_fill_cells(at.floor() + Vector2(0.5, 0.5)))
	_drag = Drag.NONE
	_relocating = false


## The cells a Mark drag from [param from] to [param to] (world positions) covers: every cell
## either end touches and all between, clipped to the world.
static func mark_cells(from: Vector2, to: Vector2, world_size: int) -> Rect2i:
	var start: Vector2i = Vector2i(from.min(to).floor())
	var end: Vector2i = Vector2i(from.max(to).floor()) + Vector2i.ONE
	var rect: Rect2i = Rect2i(start, end - start)
	return rect.intersection(Rect2i(0, 0, world_size, world_size)) if world_size > 0 else rect


func _begin_mark(on: bool) -> void:
	_drag = Drag.MARK
	_drag_start = _mouse_world()
	_mark_on = on


# Starts a fill drag of [param kind] at the mouse's cell.
func _begin_fill(kind: int) -> void:
	_drag = Drag.FILL
	_drag_start = _mouse_cell_center()
	_fill_kind = kind


# Buys a blueprint at each cell that allows it, until the rubble runs out.
func _place_fill(cells: PackedVector2Array) -> void:
	for at: Vector2 in cells:
		if not _actions.can_place(at, _fill_kind):
			continue
		if _actions.build(at, _fill_kind) == BuildingLayout.NO_BUILDING:
			return # Out of rubble.


# For each cell: whether a [param kind] could be bought there, counting the rubble the cells
# before it would use (a generator's price rises with each one).
func _placeable(cells: PackedVector2Array, kind: int) -> Array[bool]:
	var result: Array[bool] = []
	var budget: int = _run_state.amount_of(ResourceCatalog.RUBBLE)
	var bought: int = 0
	for at: Vector2 in cells:
		var cost: int = _buildings.placement_cost(kind, bought)
		var ok: bool = _actions.can_place(at, kind) and cost <= budget
		if ok:
			budget -= cost
			bought += 1
		result.append(ok)
	return result


# Cells a fill drag from the drag start to [param end] covers: a grid of fill steps from the
# start toward the end, at most max_fill of them. Extractors go one at a time, on the vent there.
func _fill_cells(end: Vector2) -> PackedVector2Array:
	if _fill_kind == BuildingCatalog.EXTRACTOR:
		return PackedVector2Array([_actions.snap(end, _fill_kind)])
	var step: float = maxf(fill_step, _buildings.layout.spacing)
	var span: Vector2 = end - _drag_start
	var counts: Vector2i = Vector2i(floori(absf(span.x) / step) + 1, floori(absf(span.y) / step) + 1)
	var direction: Vector2 = Vector2(signf(span.x) if span.x != 0.0 else 1.0, signf(span.y) if span.y != 0.0 else 1.0)
	var cells: PackedVector2Array = PackedVector2Array()
	for j: int in counts.y:
		for i: int in counts.x:
			if cells.size() >= max_fill:
				return cells
			cells.append(_drag_start + Vector2(i, j) * step * direction)
	return cells


## Picks which building's reach to preview and announces it when that changes: the ghost of
## the picked building tool, or the single selected building (where a move drag would put it).
func _update_preview() -> void:
	var at: Vector2 = Vector2.ZERO
	var kind: int = -1
	if enabled and tool >= 0 and tool < BuildingCatalog.COSTS.size():
		at = _ghost_cell(tool)
		kind = tool
	elif enabled and tool == TOOL_NONE and _selected.size() == 1:
		at = _buildings.layout.position_of(_selected[0]) + _move_offset(_mouse_world())
		kind = _buildings.layout.kind_of(_selected[0])
	if at != _preview_at or kind != _preview_kind:
		_preview_at = at
		_preview_kind = kind
		preview_changed.emit(at, kind)


## How far a move drag would shift the selection, in whole pixels (a lone extractor snaps onto the
## vent it is dragged to).
func _move_offset(mouse: Vector2) -> Vector2:
	if _drag != Drag.MOVE:
		return Vector2.ZERO
	var offset: Vector2 = (mouse.floor() + Vector2(0.5, 0.5)) - _drag_start
	if _selected.size() == 1 and _buildings.layout.has(_selected[0]):
		var from: Vector2 = _buildings.layout.position_of(_selected[0])
		offset = _actions.snap(from + offset, _buildings.layout.kind_of(_selected[0])) - from
	return offset


func _set_selection(selection: Array[int]) -> void:
	_selected = selection
	var refund: int = 0
	for slot: int in _selected:
		refund += _actions.refund_of(slot)
	_relocating = false
	if _drag == Drag.MOVE:
		_drag = Drag.NONE
	selection_changed.emit(_selected.duplicate(), refund)


func clear_selection() -> void:
	_set_selection([])


## Keeps only the selected buildings of [param kind] (the inspector's group buttons).
func narrow_selection(kind: int) -> void:
	var kept: Array[int] = []
	for slot: int in _selected:
		if _buildings.layout.has(slot) and _buildings.layout.kind_of(slot) == kind:
			kept.append(slot)
	_set_selection(kept)


## Picks the selection up to relocate it: it follows the mouse (centered on it) until a click
## puts it down where the move rules allow; Esc or right click cancels.
func start_relocate() -> void:
	_selected.assign(_selected.filter(func(slot: int) -> bool: return _buildings.layout.has(slot)))
	if _selected.is_empty():
		return
	select_tool(TOOL_NONE)
	var middle: Vector2 = Vector2.ZERO
	for slot: int in _selected:
		middle += _buildings.layout.position_of(slot)
	_drag = Drag.MOVE
	_drag_start = (middle / _selected.size()).floor() + Vector2(0.5, 0.5)
	_relocating = true


func is_relocating() -> bool:
	return _relocating


## Playtest helper (MCP): buys a `kind` blueprint at each cell with the real placement rules
## and costs in one call (PlayerActions.build). Keeps the current tool. Returns the cells it
## refused.
func debug_place(kind: int, cells: PackedVector2Array) -> PackedVector2Array:
	var refused: PackedVector2Array = PackedVector2Array()
	for cell: Vector2 in cells:
		if _actions.build(cell, kind) == BuildingLayout.NO_BUILDING:
			refused.append(cell)
	return refused


## Why a building can't go at [param at] ("" when it can), ignoring the buildings in
## [param ignore] (the ones being moved): see PlayerActions.refusal.
func refusal(at: Vector2, ignore: Array[int] = [], kind: int = -1) -> String:
	return _actions.refusal(at, ignore, kind)


## What placing or relocating would do right now, for the cursor tooltip, or {} when nothing is
## being placed. Placing: kind, count (ghosts), placeable (how many would be bought, in order,
## until the rubble runs out), vent_gas (an extractor: the gas under it, or VentSpot.NONE) with
## rubble_rate (what it would make a second), cost (their rubble), budget (rubble held), price (rubble for the
## next one), power (build power the
## network delivers afterwards), reasons (why the others are refused, with counts). Relocating:
## move true, count, kind (-1 when mixed), valid, reasons. Moves are free.
func placement_preview() -> Dictionary:
	if get_viewport().gui_get_hovered_control() != null:
		return {}
	if _drag == Drag.MOVE and not _selected.is_empty():
		return _move_preview()
	var kind: int = -1
	var cells: PackedVector2Array = PackedVector2Array()
	if _drag == Drag.FILL:
		kind = _fill_kind
		cells = _fill_cells(_mouse_cell_center())
	elif _drag == Drag.NONE and tool >= 0 and tool < BuildingCatalog.COSTS.size():
		kind = tool
		cells = PackedVector2Array([_ghost_cell(kind)])
	if kind < 0:
		return {}
	var budget: int = _run_state.amount_of(ResourceCatalog.RUBBLE)
	var left: int = budget
	var bought: int = 0
	var cost: int = 0
	var reasons: Dictionary[String, int] = {}
	var built: PackedVector2Array = PackedVector2Array()
	for at: Vector2 in cells:
		var why: String = refusal(at, [], kind)
		var price: int = _buildings.placement_cost(kind, bought)
		if why.is_empty() and price > left:
			why = "Not enough rubble (%d more)" % (price - left)
		if why.is_empty():
			left -= price
			cost += price
			bought += 1
			built.append(at)
		else:
			reasons[why] = reasons.get(why, 0) + 1
	var names_vent: bool = kind == BuildingCatalog.EXTRACTOR and not _actions.is_hidden(cells[0])
	var gas: int = _actions.vent_gas(cells[0]) if names_vent else VentSpot.NONE
	return {"kind": kind, "count": cells.size(), "placeable": bought, "cost": cost, "budget": budget,
		"price": _buildings.placement_cost(kind, 0), "power": BuildingCatalog.COSTS[kind] * bought,
		"rate": _buildings.build_rate_at(cells[0]), "vent_gas": gas, "rubble_rate": _buildings.gas_rubble_rate(gas),
		"reasons": _reason_lines(reasons, cells.size()), "wakes_den": _wakes_den(built)}


func _move_preview() -> Dictionary:
	var offset: Vector2 = _move_offset(_mouse_world())
	var kind: int = _buildings.layout.kind_of(_selected[0])
	var reasons: Dictionary[String, int] = {}
	var moved: PackedVector2Array = PackedVector2Array()
	for slot: int in _selected:
		if _buildings.layout.kind_of(slot) != kind:
			kind = -1
		if offset != Vector2.ZERO:
			moved.append(_buildings.layout.position_of(slot) + offset)
			var why: String = refusal(moved[-1], _selected, _buildings.layout.kind_of(slot))
			if not why.is_empty():
				reasons[why] = reasons.get(why, 0) + 1
	return {"move": true, "count": _selected.size(), "kind": kind, "valid": reasons.is_empty(),
		"reasons": _reason_lines(reasons, _selected.size()), "wakes_den": reasons.is_empty() and _wakes_den(moved)}


# Whether a building at any of [param cells] would wake a sleeping den.
func _wakes_den(cells: PackedVector2Array) -> bool:
	return den_circles(_dens, cells, _den_wake_radius, 0.0).values().has(true)


# "Rock in the way", or "Rock in the way (3)" when only some of several are refused for it.
static func _reason_lines(reasons: Dictionary[String, int], count: int) -> PackedStringArray:
	var lines: PackedStringArray = PackedStringArray()
	for why: String in reasons:
		lines.append(why if count == 1 else "%s (%d)" % [why, reasons[why]])
	return lines


func _update_hover() -> void:
	var slot: int = BuildingLayout.NO_BUILDING
	if enabled and tool == TOOL_NONE and _drag == Drag.NONE and get_viewport().gui_get_hovered_control() == null:
		var mouse: Vector2 = _mouse_world()
		slot = _buildings.layout.slot_at(mouse)
		if slot == BuildingLayout.NO_BUILDING and mouse.distance_to(_buildings.network.core_position) <= core_click_radius:
			slot = Network.CORE
	if slot != _hovered:
		_hovered = slot
		hover_changed.emit(slot)


func _can_move(offset: Vector2) -> bool:
	return _actions.can_move(_selected, offset)


func _mouse_world() -> Vector2:
	# From the last mouse event rather than get_global_mouse_position(), which follows the OS
	# cursor and misses simulated input (MCP playtests); recomputed each call so camera pans
	# count.
	return get_canvas_transform().affine_inverse() * _mouse_screen


func _mouse_cell_center() -> Vector2:
	return _mouse_world().floor() + Vector2(0.5, 0.5)


# The cell a ghost of [param kind] stands on: the mouse's, or the vent an extractor snaps onto.
func _ghost_cell(kind: int) -> Vector2:
	return _actions.snap(_mouse_cell_center(), kind)
