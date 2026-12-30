class_name FrontDirector
extends Node
## Fronts (user, 2026-12-30, #80; DESIGN.md "Enemy flow"): the spots on the map's edge where the
## flow of enemies enters a surface run. A run has a set number of them, spread evenly round the
## edge from a direction rolled per run, and no new one opens by itself. Each front adds enemies
## (WaveDirector.extra_front_share) instead of splitting the flow.
##
## Every front stands on ground with a way to the core: this node asks for the ground enemies'
## distance field (`flow_wanted`), takes the spot on the edge nearest each wanted direction
## (`read_flow()`), and GpuWorld puts an unseen structure there for the enemies to spawn around.

## Asks the world to read the distance field (GpuWorld.request_flow_read); read_flow() takes it.
signal flow_wanted
## Asks the world to open front [param slot] at [param at] (world px).
signal front_requested(slot: int, at: Vector2)
## The fronts were found: slot -> position. Sent once a run.
signal fronts_found(fronts: Dictionary[int, Vector2])
## The fronts enemies can come out of changed (slot -> direction from the core).
signal sources_changed(fronts: Dictionary[int, float])

## Most fronts at once (they use the nests' slots, GpuWorld.NEST_SLOTS).
const MAX_SLOTS: int = 8
## Rendered frames between two reads of the field while no spot has turned up (they also run while
## the game is paused, as it is at the start).
const LOOK_FRAMES: int = 10

## Fronts in a run (user: one; research adds more, #82).
@export_range(1, 8) var front_count: int = 1
## How far from the map's border a front stands, in flow cells.
@export_range(1, 32) var border_cells: int = 4

## The core, to turn positions into directions.
var center: Vector2 = Vector2.ZERO

var _positions: Dictionary[int, Vector2] = {}
# The first front's wanted direction; the others follow evenly round the core.
var _first_angle: float = 0.0
var _looking: bool = false
var _frames: int = 0
# Fronts with a path to the core at the last report, and those that ever had one (bit per slot).
var _open: int = 0
var _was_open: int = 0


## Starts a run: rolls the first front's direction and looks for the spots.
func start(run_seed: int) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash([run_seed, "fronts"])
	_first_angle = rng.randf_range(-PI, PI)
	_positions.clear()
	_open = 0
	_was_open = 0
	_frames = 0
	_looking = true
	flow_wanted.emit()


func _process(_delta: float) -> void:
	if not _looking:
		return
	_frames += 1
	if _frames % LOOK_FRAMES == 0:
		flow_wanted.emit()


## Takes the distance field ([param dist], [param size]² cells of [param cell] px): opens the
## fronts once the map's edge can be reached.
func read_flow(dist: PackedFloat32Array, size: int, cell: float) -> void:
	if not _looking or dist.size() != size * size:
		return
	var cells: Array[Vector2i] = find_spots(dist, size, wanted_angles(_first_angle, mini(front_count, MAX_SLOTS)), border_cells)
	if cells.is_empty():
		return # The map isn't made yet.
	_looking = false
	for slot: int in cells.size():
		_positions[slot] = (Vector2(cells[slot]) + Vector2(0.5, 0.5)) * cell
		front_requested.emit(slot, _positions[slot])
	fronts_found.emit(_positions.duplicate())
	sources_changed.emit(sources())


## Which structures have a path to the core (GpuWorld.structures_open; fronts are the first bits).
func set_open(open: int) -> void:
	var before: Dictionary[int, float] = sources()
	_open = open & ((1 << MAX_SLOTS) - 1)
	_was_open |= _open
	var now: Dictionary[int, float] = sources()
	if now != before:
		sources_changed.emit(now)


## The fronts on the map: slot -> position.
func positions() -> Dictionary[int, Vector2]:
	return _positions.duplicate()


## The fronts enemies can come out of: slot -> direction from the core. A front counts from the
## moment it is found (it was picked for its path), until the ground round it is closed off.
func sources() -> Dictionary[int, float]:
	var list: Dictionary[int, float] = {}
	for slot: int in _positions:
		if _open & (1 << slot) != 0 or _was_open & (1 << slot) == 0:
			list[slot] = (_positions[slot] - center).angle()
	return list


## [param count] directions spread evenly round the core, from [param first] on.
static func wanted_angles(first: float, count: int) -> PackedFloat32Array:
	var angles: PackedFloat32Array = PackedFloat32Array()
	for i: int in count:
		angles.append(wrapf(first + TAU * i / count, -PI, PI))
	return angles


## The cell for each of the [param wanted] directions, on the [param size]² distance field [param dist]:
## the reached cell nearest that direction on the ring [param border] cells inside the map's border. Without
## one there, rings farther in are tried, so a map whose edge is cut off still gets its fronts.
## Two fronts keep at least half their even spacing apart; one with no such spot is left out.
static func find_spots(dist: PackedFloat32Array, size: int, wanted: PackedFloat32Array, border: int) -> Array[Vector2i]:
	const RING_STEP: int = 4
	var middle: Vector2 = Vector2(size, size) * 0.5
	var least_gap: float = PI / maxi(wanted.size(), 1)
	var spots: Array[Vector2i] = []
	var taken: Array[float] = []
	for angle: float in wanted:
		var best: Vector2i = Vector2i(-1, -1)
		var inset: int = maxi(border, 1)
		while best.x < 0 and inset < size * 0.25:
			var best_off: float = INF
			for at: Vector2i in _ring(size, inset):
				var direction: float = (Vector2(at) + Vector2(0.5, 0.5) - middle).angle()
				var off: float = absf(angle_difference(angle, direction))
				if off >= best_off or not _roomy(dist, size, at):
					continue
				if taken.all(func(other: float) -> bool: return absf(angle_difference(other, direction)) >= least_gap):
					best = at
					best_off = off
			inset += RING_STEP
		if best.x >= 0:
			spots.append(best)
			taken.append((Vector2(best) + Vector2(0.5, 0.5) - middle).angle())
	return spots


# The cells of the square ring [param inset] cells inside the border.
static func _ring(size: int, inset: int) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var far: int = size - 1 - inset
	for i: int in range(inset, far):
		cells.append(Vector2i(i, inset))
		cells.append(Vector2i(far, i))
		cells.append(Vector2i(size - 1 - i, far))
		cells.append(Vector2i(inset, size - 1 - i))
	return cells


# Whether the cell and its 8 neighbors all have a path to the core: room to pour out of.
static func _roomy(dist: PackedFloat32Array, size: int, at: Vector2i) -> bool:
	for dy: int in range(-1, 2):
		for dx: int in range(-1, 2):
			var index: int = (at.y + dy) * size + at.x + dx
			if dist[index] >= GpuWorld.INF_DIST * 0.5:
				return false
	return true
