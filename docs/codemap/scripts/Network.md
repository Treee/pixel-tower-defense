# Network

`game/network.gd` · extends `RefCounted`

The supply network: the core and built transmitters are relays. Relays within link range of each other can link; everything that can reach the core that way is connected. Any other building (turret, generator, blueprint) hangs off the nearest connected relay in reach.

Two structures over the connected relays (user, 2026-12-16, transmitter mesh):
- the **tree**: each relay's first hop toward the core (fewest hops). The supply scheduler orders and serves connections along it (parent_of, children).
- the **mesh**: the links packets travel. Each relay links to its `mesh_neighbors` nearest relays in reach (a link counts if either end picks it), plus its tree link, so parallel chains and loops share the load and a lost transmitter can be routed round. Packets choose their way one relay at a time (`next_hops()`): any link that brings them one hop closer to their destination. Pure data, rebuilt from a BuildingLayout whenever buildings change, so it can be tested.

## Properties

- `link_range: float = 24.0`: How far a relay reaches: to other relays, and to the buildings it supplies.
- `mesh_neighbors: int = 4`: How many of its nearest relays in reach each relay links to (0: the tree only).
- `core_position: Vector2 = Vector2.ZERO`
- `version: int = 0`: Goes up by one at every rebuild, so callers can tell their cached views went stale.

## Constants

- `CORE: int = -2`: Relay id of the core (building slots are 0 and up).

Also: `NONE: int = -1`

## Methods

- `_init(core_at: Vector2 = Vector2.ZERO, reach: float = 24.0) -> void`
- `rebuild(layout: BuildingLayout) -> void`: Recomputes links and connections from *layout*.
- `planned_anchor_at(at: Vector2) -> int`: The planned relay (the core or a transmitter, built or blueprint, that is or will be connected) a new building at *at* would hang off: the nearest one in reach, or NONE.
- `nearest_planned_relay(at: Vector2) -> int`: The nearest planned relay at any distance (to show how far off a building out of reach is).
- `is_planned_linked(slot: int) -> bool`: Whether *slot* will be connected once every blueprint is built.
- `is_planned_relay(id: int) -> bool`: Whether *id* is a planned relay (connected, or will be once blueprints are built).
- `position_of(id: int) -> Vector2`: Where relay or building *id* stands (the core for CORE).
- `is_linked(slot: int) -> bool`
- `is_relay(id: int) -> bool`: Whether *id* is a connected relay (the core, or a built transmitter linked to it).
- `relay_of(slot: int) -> int`: The connected relay a building hangs off (a connected transmitter: itself), or NONE.
- `parent_of(relay: int) -> int`: The next relay toward the core in the tree from connected relay *relay* (NONE for the core).
- `children(relay: int) -> Array[int]`: What hangs directly off *relay* in the tree: the relays whose first hop home it is and the other buildings linked to it, in slot order.
- `neighbors(relay: int) -> Array[int]`: The relays connected relay *relay* is linked to in the mesh, in relay order.
- `carries_nothing(relay: int) -> bool`: Whether relay *relay* (built or blueprint) has nothing hanging off it in the planned network: no building or other relay links through it, so moving it cuts nothing off.
- `next_hops(node: int, target: int) -> Array[int]`: Where a packet standing at *node* (the core, a connected relay, or the linked building it set out from) may go next on its way to *target* (a building slot, or CORE): every node one hop closer, in relay order. A building leaves by its own relay; the target's relay hands the packet to the target. Empty when *target* can't be reached from there, or when *node* is a relay and the target itself.
- `path(from: int, to: int) -> PackedVector2Array`: One shortest way from *from* (CORE or a linked building slot) to *to* (a slot, or CORE) as waypoints, taking the first choice at every relay (packets choose by link load as they go). Empty if there is no way.
- `has_link(a: Vector2, b: Vector2) -> bool`: Whether a link joins *a* and *b* (either way round): packets may only travel links that still exist.
- `links() -> Array[PackedVector2Array]`: Line segments to draw: every mesh link between connected relays, and each other linked building to its relay.

## Private methods

`_spread`, `_mesh`, `_join`, `_anchors`, `_cell_of`, `_grid_of`, `_order_of`, `_in_reach`, `_nearest_in`, `_nearest`, `_children_of`, `_steps_toward`, `_steps_from`, `_hops_to`

## Uses

[BuildingCatalog](BuildingCatalog.md), [BuildingLayout](BuildingLayout.md)

## Used by

[BotPlayer](BotPlayer.md), [BuildController](BuildController.md), [Buildings](Buildings.md), [Hud](Hud.md), [SupplyQueue](SupplyQueue.md), [SupplyScheduler](SupplyScheduler.md)

## Tested by

[test_inspector](test_inspector.md), [test_network](test_network.md), [test_supply](test_supply.md), [test_supply_queue](test_supply_queue.md)
