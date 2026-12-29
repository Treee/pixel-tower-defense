class_name BuildingLayout
extends RefCounted
## The player's buildings as numbered slots: position, kind and build progress per slot.
## Slots match the GPU turret buffer, so a removed building leaves a free slot that the next
## placement reuses. A building starts as a blueprint and is built once it has received its
## cost in build power. Pure data and rules (spacing, core clearance), no nodes, so it can be
## unit tested.

const NO_BUILDING: int = -1

## Side of every building's square body, in world pixels.
const BODY: int = 5
## Minimum distance between building centers on either axis, in world pixels: BODY + 1 leaves
## a 1 px gap, so bodies never touch but builds can be packed tight.
var spacing: float = 6.0
var center: Vector2 = Vector2.ZERO
## Buildings must stay at least this far from the center (keeps the core clear).
var core_clearance: float = 0.0

var _positions: PackedVector2Array = PackedVector2Array()
var _kinds: PackedInt32Array = PackedInt32Array()
var _progress: PackedInt32Array = PackedInt32Array()
var _costs: PackedInt32Array = PackedInt32Array()
# Freed slots, the last one freed on top: add() takes that one, so reuse costs the same however
# many are free (2026-12-28; it used to sort them all to take the lowest).
var _free: PackedInt32Array = PackedInt32Array()
# Kind -> how many stand (blueprints and ruins included), and how many of those are built. Kept
# up to date on every change, so nothing walks every slot to count (100k buildings, 2026-12-28).
var _kind_counts: Dictionary[int, int] = {}
var _built_counts: Dictionary[int, int] = {}
## Spatial grid (2026-12-15): bucket -> slots whose center lies in it, so spacing and
## hit checks look only at nearby buildings instead of all of them (the bot checks thousands
## of spots a decision; scanning every building each time cost it 50-65 ms late in a run).
const BUCKET: float = 8.0
var _buckets: Dictionary[Vector2i, PackedInt32Array] = {}
## Spacing mask (2026-12-16, enable_mask): per world pixel, how many buildings stand too close
## for a building centered on that pixel, kept up to date on add, move and remove. can_place
## then reads one byte for a spot on a pixel center (all of the bot's spots and the build
## tool's) instead of looking up nearby buildings.
var _crowd: PackedByteArray = PackedByteArray()
var _mask_size: int = 0
## Counts removes and moves: whenever it changes, ground may have come free (the bot forgets
## the spots it found no room in).
var freed: int = 0
## Most slots there can be (the GPU world's building buffer size); 0 = no limit. Once every
## slot is taken, [method add] refuses and [method can_place] says no.
var max_slots: int = 0


func _init(layout_center: Vector2 = Vector2.ZERO, clearance: float = 0.0) -> void:
	center = layout_center
	core_clearance = clearance


## Adds a blueprint that needs [param cost] build power and returns its slot (the last
## freed slot if there is one). A cost of 0 makes it built at once. Returns [constant NO_BUILDING] when
## every slot is taken (see [member max_slots]).
func add(at: Vector2, kind: int, cost: int = 0) -> int:
	if is_full():
		return NO_BUILDING
	var slot: int
	if _free.is_empty():
		slot = _positions.size()
		_positions.append(at)
		_kinds.append(kind)
		_progress.append(0)
		_costs.append(cost)
	else:
		slot = _free[-1]
		_free.resize(_free.size() - 1)
		_positions[slot] = at
		_kinds[slot] = kind
		_progress[slot] = 0
		_costs[slot] = cost
	_kind_counts[kind] = count_of(kind) + 1
	if is_built(slot):
		_built_counts[kind] = built_count_of(kind) + 1
	_bucket_add(slot)
	_stamp(slot, 1)
	return slot


## True when every slot up to [member max_slots] is in use, so no new building fits anywhere.
func is_full() -> bool:
	return max_slots > 0 and _free.is_empty() and _positions.size() >= max_slots


func remove(slot: int) -> void:
	if not has(slot):
		return
	_bucket_remove(slot)
	_stamp(slot, -1)
	var kind: int = _kinds[slot]
	_kind_counts[kind] -= 1
	if is_built(slot):
		_built_counts[kind] -= 1
	_kinds[slot] = NO_BUILDING
	_free.append(slot)
	freed += 1


func move(slot: int, at: Vector2) -> void:
	if has(slot):
		_bucket_remove(slot)
		_stamp(slot, -1)
		_positions[slot] = at
		_bucket_add(slot)
		_stamp(slot, 1)
		freed += 1


## Keeps a spacing mask for a [param world_size] map (see _crowd), stamped from the buildings
## already standing.
func enable_mask(world_size: int) -> void:
	_mask_size = world_size
	_crowd = PackedByteArray()
	_crowd.resize(world_size * world_size)
	for slot: int in slot_end():
		if has(slot):
			_stamp(slot, 1)


# Adds [param change] at every pixel whose center is closer than spacing (on both axes) to
# [param slot]'s center.
func _stamp(slot: int, change: int) -> void:
	if _mask_size <= 0:
		return
	var at: Vector2 = _positions[slot]
	for y: int in range(maxi(floori(at.y - spacing), 0), mini(ceili(at.y + spacing), _mask_size - 1) + 1):
		if absf(y + 0.5 - at.y) >= spacing:
			continue
		for x: int in range(maxi(floori(at.x - spacing), 0), mini(ceili(at.x + spacing), _mask_size - 1) + 1):
			if absf(x + 0.5 - at.x) < spacing:
				var index: int = y * _mask_size + x
				_crowd[index] = clampi(_crowd[index] + change, 0, 255)


static func _bucket_of(at: Vector2) -> Vector2i:
	return Vector2i((at / BUCKET).floor())


func _bucket_add(slot: int) -> void:
	var key: Vector2i = _bucket_of(_positions[slot])
	var list: PackedInt32Array = _buckets.get(key, PackedInt32Array())
	list.append(slot)
	_buckets[key] = list


func _bucket_remove(slot: int) -> void:
	var key: Vector2i = _bucket_of(_positions[slot])
	var list: PackedInt32Array = _buckets.get(key, PackedInt32Array())
	var index: int = list.find(slot)
	if index >= 0:
		list.remove_at(index)
	if list.is_empty():
		_buckets.erase(key)
	else:
		_buckets[key] = list


# Slots whose centers lie within [param reach] (on either axis) of [param at]'s bucket
# neighbourhood: a superset of those within reach; callers test the exact distance.
func _near(at: Vector2, reach: float) -> PackedInt32Array:
	var result: PackedInt32Array = PackedInt32Array()
	var low: Vector2i = _bucket_of(at - Vector2(reach, reach))
	var high: Vector2i = _bucket_of(at + Vector2(reach, reach))
	for y: int in range(low.y, high.y + 1):
		for x: int in range(low.x, high.x + 1):
			var list: PackedInt32Array = _buckets.get(Vector2i(x, y), PackedInt32Array())
			if not list.is_empty():
				result.append_array(list)
	return result


func has(slot: int) -> bool:
	return slot >= 0 and slot < _kinds.size() and _kinds[slot] != NO_BUILDING


func position_of(slot: int) -> Vector2:
	return _positions[slot]


func kind_of(slot: int) -> int:
	return _kinds[slot]


func is_built(slot: int) -> bool:
	return has(slot) and _progress[slot] >= _costs[slot]


## Build power received so far.
func progress_of(slot: int) -> int:
	return _progress[slot]


func cost_of(slot: int) -> int:
	return _costs[slot]


## Build power still missing.
func remaining(slot: int) -> int:
	return maxi(_costs[slot] - _progress[slot], 0) if has(slot) else 0


## Delivers [param amount] build power; returns true when this finished the building.
func add_progress(slot: int, amount: int) -> bool:
	if not has(slot) or is_built(slot):
		return false
	_progress[slot] = mini(_progress[slot] + amount, _costs[slot])
	if not is_built(slot):
		return false
	_built_counts[_kinds[slot]] = built_count_of(_kinds[slot]) + 1
	return true


## Turns a built building back into a blueprint with no progress (destroyed: a ruin that is
## rebuilt like any blueprint). Keeps its slot, position and kind.
func ruin(slot: int) -> void:
	if not has(slot):
		return
	var was_built: bool = is_built(slot)
	_progress[slot] = 0
	if was_built and not is_built(slot):
		_built_counts[_kinds[slot]] -= 1


## How many buildings stand, blueprints and ruins included.
func count() -> int:
	return _kinds.size() - _free.size()


## How many buildings of [param kind] stand, blueprints and ruins included.
func count_of(kind: int) -> int:
	return _kind_counts.get(kind, 0)


## How many buildings of [param kind] are built.
func built_count_of(kind: int) -> int:
	return _built_counts.get(kind, 0)


## All slots in use, lowest first. Builds the whole list (slow with 100k buildings): in code that
## runs often use [method count], [method built_count_of], [method slots_in_rect] or a walk up to
## [method slot_end].
func slots() -> Array[int]:
	var result: Array[int] = []
	for slot: int in _kinds.size():
		if _kinds[slot] != NO_BUILDING:
			result.append(slot)
	return result


## One past the highest slot ever used: every slot lies below it (freed ones included, see
## has), for walking all slots without building a list.
func slot_end() -> int:
	return _kinds.size()


## The slot whose body covers [param at], or NO_BUILDING.
func slot_at(at: Vector2) -> int:
	for slot: int in _near(at, BODY * 0.5):
		var offset: Vector2 = (at - _positions[slot]).abs()
		if offset.x <= BODY * 0.5 and offset.y <= BODY * 0.5:
			return slot
	return NO_BUILDING


## The slots whose centers lie in [param rect], lowest first. Looks only at the buckets the rect
## covers (a scan of every slot when the rect spans more buckets than there are buildings).
func slots_in_rect(rect: Rect2) -> Array[int]:
	var result: Array[int] = []
	var area: Rect2 = rect.abs()
	var low: Vector2i = _bucket_of(area.position)
	var high: Vector2i = _bucket_of(area.end)
	if (high.x - low.x + 1) * (high.y - low.y + 1) > _kinds.size():
		for slot: int in slot_end():
			if has(slot) and area.has_point(_positions[slot]):
				result.append(slot)
		return result
	for y: int in range(low.y, high.y + 1):
		for x: int in range(low.x, high.x + 1):
			for slot: int in _buckets.get(Vector2i(x, y), PackedInt32Array()):
				if area.has_point(_positions[slot]):
					result.append(slot)
	result.sort()
	return result


## Whether a building fits at [param at]: clear of the core and [member spacing] away from
## every building except those in [param ignore] (the ones moving), with a slot free for a new
## one (moving needs none).
func can_place(at: Vector2, ignore: Array[int] = []) -> bool:
	if ignore.is_empty() and is_full():
		return false
	if at.distance_to(center) < core_clearance:
		return false
	if _mask_size > 0 and ignore.is_empty() and at.x - floorf(at.x) == 0.5 and at.y - floorf(at.y) == 0.5 \
			and at.x >= 0.0 and at.y >= 0.0 and at.x < _mask_size and at.y < _mask_size:
		return _crowd[floori(at.y) * _mask_size + floori(at.x)] == 0
	for slot: int in _near(at, spacing):
		var offset: Vector2 = (_positions[slot] - at).abs()
		if not ignore.has(slot) and offset.x < spacing and offset.y < spacing:
			return false
	return true


## Whether every slot in [param group] can move by [param offset] (they may not land on
## each other either, but they keep their spacing since they move together).
func can_move(group: Array[int], offset: Vector2) -> bool:
	for slot: int in group:
		if not can_place(_positions[slot] + offset, group):
			return false
	return true
