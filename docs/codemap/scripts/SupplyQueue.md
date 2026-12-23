# SupplyQueue

`game/supply_queue.gd` · extends `RefCounted`

One request queue for a frame of dispatch: slot -> since when it has waited, and a fast pick that gives the same answer as SupplyScheduler.pick. Where every relay below the branch is First come (the default) the pick is the oldest request in the branch's span of ranks, ties to the lower rank: a segment tree over the ranks answers that in O(log n), so the many picks of one frame (49 sources, each its own branch, then the core) don't each walk the whole tree (~0.4 ms a pick at 780 buildings: 40+ ms frames). Round robin branches use the tree walk. Change the requests only through put() and erase().

## Properties

- `waiting: Dictionary[int, float] = {}`: The requests: read it, don't write it.

## Methods

- `_init(requests: Dictionary[int, float] = {}) -> void`
- `is_empty() -> bool`
- `has(slot: int) -> bool`
- `put(slot: int, since: float) -> void`: *slot* waits since *since* (a new request, or a new since for one).
- `erase(slot: int) -> void`
- `pick(branch: int, scheduler: SupplyScheduler, network: Network) -> int`: The request below *branch* that gets the next packet, or Network.NONE.

## Private methods

`_build`, `_set_leaf`, `_pull`

## Uses

[Network](Network.md), [SupplyScheduler](SupplyScheduler.md)

## Used by

[Buildings](Buildings.md)

## Tested by

[test_supply_queue](test_supply_queue.md)
