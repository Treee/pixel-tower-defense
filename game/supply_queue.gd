class_name SupplyQueue
extends RefCounted
## One request queue for a frame of dispatch: slot -> since when it has waited, and a fast
## pick that gives the same answer as SupplyScheduler.pick. Where every relay below the branch
## is First come (the default) the pick is the oldest request in the branch's span of ranks,
## ties to the lower rank: a segment tree over the ranks answers that in O(log n), so the many
## picks of one frame (49 sources, each its own branch, then the core) don't each walk the
## whole tree (~0.4 ms a pick at 780 buildings: 40+ ms frames). Round robin branches use the
## tree walk. Change the requests only through put() and erase().

## The requests: read it, don't write it.
var waiting: Dictionary[int, float] = {}

# Segment tree over ranks (SupplyScheduler.rank_of): node i covers its leaves; leaf _leaves + r
# is rank r. Each node holds its oldest request (since, rank; rank -1 = none).
var _leaves: int = 0
var _since: PackedFloat64Array = PackedFloat64Array()
var _rank: PackedInt32Array = PackedInt32Array()
var _slot_at: PackedInt32Array = PackedInt32Array() # rank -> slot
var _built_for: Vector2i = Vector2i(-1, -1)
# What put/erase need to find a slot's rank once the tree is built.
var _scheduler: SupplyScheduler
var _network: Network


func _init(requests: Dictionary[int, float] = {}) -> void:
	waiting = requests


func is_empty() -> bool:
	return waiting.is_empty()


func has(slot: int) -> bool:
	return waiting.has(slot)


## [param slot] waits since [param since] (a new request, or a new since for one).
func put(slot: int, since: float) -> void:
	if waiting.has(slot) and waiting[slot] == since:
		return
	waiting[slot] = since
	if _leaves > 0:
		_set_leaf(slot, since)


func erase(slot: int) -> void:
	if waiting.has(slot):
		waiting.erase(slot)
		if _leaves > 0:
			_set_leaf(slot, INF)


## The request below [param branch] that gets the next packet, or Network.NONE.
func pick(branch: int, scheduler: SupplyScheduler, network: Network) -> int:
	if not scheduler.all_first_come(branch, network):
		return scheduler.pick(branch, network, waiting)
	if _built_for != scheduler.index_key(network):
		_build(scheduler, network)
	var span: Vector2i = scheduler.span_of(branch, network)
	# Bottom-up range query over leaves [span.x, span.y).
	var best_since: float = INF
	var best_rank: int = -1
	var lo: int = span.x + _leaves
	var hi: int = span.y + _leaves
	while lo < hi:
		if lo & 1:
			if _rank[lo] >= 0 and (best_rank < 0 or _since[lo] < best_since
					or (_since[lo] == best_since and _rank[lo] < best_rank)):
				best_since = _since[lo]
				best_rank = _rank[lo]
			lo += 1
		if hi & 1:
			hi -= 1
			if _rank[hi] >= 0 and (best_rank < 0 or _since[hi] < best_since
					or (_since[hi] == best_since and _rank[hi] < best_rank)):
				best_since = _since[hi]
				best_rank = _rank[hi]
		lo >>= 1
		hi >>= 1
	return Network.NONE if best_rank < 0 else _slot_at[best_rank]


func _build(scheduler: SupplyScheduler, network: Network) -> void:
	_scheduler = scheduler
	_network = network
	_built_for = scheduler.index_key(network)
	var count: int = scheduler.rank_count(network)
	_leaves = 1
	while _leaves < count:
		_leaves *= 2
	_since.resize(_leaves * 2)
	_since.fill(INF)
	_rank.resize(_leaves * 2)
	_rank.fill(-1)
	_slot_at.resize(_leaves)
	_slot_at.fill(-1)
	for slot: int in waiting:
		var rank: int = scheduler.rank_of(slot, network)
		if rank >= 0:
			_since[_leaves + rank] = waiting[slot]
			_rank[_leaves + rank] = rank
			_slot_at[rank] = slot
	for node: int in range(_leaves - 1, 0, -1):
		_pull(node)


# Leaf of [param slot]'s rank waits since [param since] (INF: not waiting); fixes its ancestors.
func _set_leaf(slot: int, since: float) -> void:
	if _built_for != _scheduler.index_key(_network):
		_leaves = 0 # Ranks changed: build again at the next pick.
		_built_for = Vector2i(-1, -1)
		return
	var rank: int = _scheduler.rank_of(slot, _network)
	if rank < 0:
		return
	var node: int = _leaves + rank
	_slot_at[rank] = slot
	_since[node] = since
	_rank[node] = rank if since < INF else -1
	node >>= 1
	while node >= 1:
		_pull(node)
		node >>= 1


# Node [param node] holds the older of its children's requests (ties: the left, lower ranks).
func _pull(node: int) -> void:
	var left: int = node * 2
	var right: int = left + 1
	if _rank[right] >= 0 and (_rank[left] < 0 or _since[right] < _since[left]):
		_since[node] = _since[right]
		_rank[node] = _rank[right]
	else:
		_since[node] = _since[left]
		_rank[node] = _rank[left]
