class_name ActivityMap
extends RefCounted
## Where the fighting is (user, 2026-12-15): a coarse heat grid over the world. The damage
## enemies take adds heat where they stand when hit (Main feeds it from GpuWorld.enemies_hit);
## heat fades with a half-life, so the map shows where the action is now and where it moved away
## from. The bot puts its fronts on the hot spots and its economy where it is cold.
## Pure data (no nodes), so it can be unit tested.

## Cell size in world pixels (each side).
var cell: float = 16.0
## Seconds (game time) for heat to fade to half.
var half_life: float = 60.0

var _size: int = 0
var _heat: PackedFloat32Array = PackedFloat32Array()


func _init(world_size: int = 512, cell_px: float = 16.0, fade_half_life: float = 60.0) -> void:
	cell = cell_px
	half_life = fade_half_life
	_size = ceili(world_size / cell)
	_heat.resize(_size * _size)


## Adds [param amount] of heat at [param at] (a world position).
func add(at: Vector2, amount: float) -> void:
	var index: int = _index(_cell_of(at))
	if index >= 0 and amount > 0.0:
		_heat[index] += amount


## Lets [param seconds] of game time pass: every cell fades by the half-life.
func fade(seconds: float) -> void:
	if seconds <= 0.0:
		return
	var keep: float = pow(0.5, seconds / half_life)
	for i: int in _heat.size():
		_heat[i] *= keep


func clear() -> void:
	_heat.fill(0.0)


## Heat in the cell at [param at].
func heat_at(at: Vector2) -> float:
	var index: int = _index(_cell_of(at))
	return _heat[index] if index >= 0 else 0.0


## Heat summed over the cells within [param radius] of [param at] (whole cells by their centers).
func heat_near(at: Vector2, radius: float) -> float:
	var total: float = 0.0
	var reach: int = ceili(radius / cell)
	var center: Vector2i = _cell_of(at)
	for y: int in range(center.y - reach, center.y + reach + 1):
		for x: int in range(center.x - reach, center.x + reach + 1):
			var index: int = _index(Vector2i(x, y))
			if index >= 0 and _center_of(Vector2i(x, y)).distance_to(at) <= radius + cell * 0.5:
				total += _heat[index]
	return total


## Every cell with at least [param min_heat]: its world rectangle -> its heat (for drawing).
func warm_cells(min_heat: float) -> Dictionary[Rect2, float]:
	var cells: Dictionary[Rect2, float] = {}
	for i: int in _heat.size():
		if _heat[i] >= min_heat:
			cells[Rect2(Vector2(i % _size, floori(i / float(_size))) * cell, Vector2(cell, cell))] = _heat[i]
	return cells


## Cells on a side.
func size() -> int:
	return _size


## Every cell's heat, row by row from the top left (a copy).
func values() -> PackedFloat32Array:
	return _heat.duplicate()


func max_heat() -> float:
	var best: float = 0.0
	for value: float in _heat:
		best = maxf(best, value)
	return best


## The hottest places, at most [param count], each at least [param spacing] px from the others,
## with heat of at least [param min_heat] and [param share] of the hottest cell's. Each is the
## heat-weighted middle of its cell and the eight round it, hottest first.
func hot_spots(count: int, min_heat: float, share: float, spacing: float) -> Array[Vector2]:
	var spots: Array[Vector2] = []
	var floor_heat: float = maxf(min_heat, max_heat() * share)
	if floor_heat <= 0.0:
		return spots
	var cells: Array[int] = []
	for i: int in _heat.size():
		if _heat[i] >= floor_heat:
			cells.append(i)
	cells.sort_custom(func(a: int, b: int) -> bool: return _heat[a] > _heat[b])
	for i: int in cells:
		var at: Vector2 = _middle(Vector2i(i % _size, floori(i / float(_size))))
		var apart: bool = true
		for other: Vector2 in spots:
			if other.distance_to(at) < spacing:
				apart = false
				break
		if apart:
			spots.append(at)
			if spots.size() >= count:
				break
	return spots


# The heat-weighted middle of [param c] and its eight neighbors.
func _middle(c: Vector2i) -> Vector2:
	var sum: Vector2 = Vector2.ZERO
	var weight: float = 0.0
	for y: int in range(c.y - 1, c.y + 2):
		for x: int in range(c.x - 1, c.x + 2):
			var index: int = _index(Vector2i(x, y))
			if index >= 0 and _heat[index] > 0.0:
				sum += _center_of(Vector2i(x, y)) * _heat[index]
				weight += _heat[index]
	return sum / weight if weight > 0.0 else _center_of(c)


func _cell_of(at: Vector2) -> Vector2i:
	return Vector2i(floori(at.x / cell), floori(at.y / cell))


func _center_of(c: Vector2i) -> Vector2:
	return (Vector2(c) + Vector2(0.5, 0.5)) * cell


func _index(c: Vector2i) -> int:
	if c.x < 0 or c.y < 0 or c.x >= _size or c.y >= _size:
		return -1
	return c.y * _size + c.x
