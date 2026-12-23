# test_supply_queue

`test/unit/test_supply_queue.gd` · extends `GutTest`

SupplyQueue's fast pick gives the same answer as SupplyScheduler.pick (the tree walk), also while requests leave and come back within a frame.

## Properties

- `buildings: Buildings`
- `relays: Array[int] = []`
- `slots: Array[int] = []`

## Constants

`CORE_AT: Vector2 = Vector2(128, 128)`

## Methods

- `before_each() -> void`
- `test_first_come_pick_matches_the_tree_walk() -> void`
- `test_round_robin_branches_match_the_tree_walk() -> void`
- `test_a_new_order_changes_the_pick() -> void`

## Private methods

`_requests`, `_check_same`

## Uses

[BuildingCatalog](BuildingCatalog.md), [BuildingLayout](BuildingLayout.md), [Buildings](Buildings.md), [Network](Network.md), [RunState](RunState.md), [SupplyQueue](SupplyQueue.md), [SupplyScheduler](SupplyScheduler.md)
