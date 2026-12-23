# Network

`game/network.gd` · extends `RefCounted`

The power grid's shape (DESIGN.md "Power grid", 2026-12-23): the core and built transmitters are relays. Relays within link range of each other can link; everything that can reach the core that way is connected. Any other building (turret, generator, blueprint) hangs off the nearest connected relay in reach. Links carry no load: they only decide who is connected (and Buildings draws the build power flowing along them).

The drawn links are the **tree**: each relay's first hop toward the core (fewest hops; parent_of, children), and each other building to its relay; Buildings draws the flow along them. Any two relays in reach of each other are joined though (user, 2026-12-23: no mesh), so power goes round a dark transmitter whenever another relay in reach carries on (relays_in_reach; Buildings walks it). Pure data, so it can be tested. rebuild() redoes everything (a transmitter built, wrecked, sold or moved); add_building / remove_building change only what one placed or sold building touches, since a turret or a blueprint transmitter leaves the connected relays as they are.

## Properties

- `link_range: float = 24.0`: How far a relay reaches: to other relays, and to the buildings it supplies.
- `core_position: Vector2 = Vector2.ZERO`
- `version: int = 0`: Goes up by one at every rebuild, so callers can tell their cached views went stale.

## Constants

- `CORE: int = -2`: Relay id of the core (building slots are 0 and up).

Also: `NONE: int = -1`

## Methods

- `_init(core_at: Vector2 = Vector2.ZERO, reach: float = 24.0) -> void`
- `rebuild(layout: BuildingLayout) -> void`: Recomputes links and connections from *layout*.
- `add_building(layout: BuildingLayout, slot: int) -> void`: Adds *slot*, just placed in *layout*: any building but a built transmitter (those come in through rebuild). A turret or generator only hangs off its relays; a blueprint transmitter also redoes the planned network, which it may extend.
- `remove_building(layout: BuildingLayout, slot: int) -> void`: Takes out *slot*, already gone from *layout*: anything but a connected relay (losing one of those needs rebuild).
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
- `carries_nothing(relay: int) -> bool`: Whether relay *relay* (built or blueprint) has nothing hanging off it in the planned network: no building or other relay links through it, so moving it cuts nothing off.
- `connected_relays() -> Array[int]`: The connected relays (the core first), nearest the core first: each relay comes after its parent_of.
- `relays_in_reach(at: Vector2) -> Array[int]`: The connected relays within link_range of *at* (in no particular order).
- `links() -> Array[PackedVector2Array]`: Line segments to draw: each connected relay to its next relay toward the core, and each other linked building to its relay.

## Private methods

`_rebuild_planned`, `_transmitters`, `_attach`, `_detach`, `_spread`, `_anchors`, `_cell_of`, `_grid_of`, `_order_of`, `_in_reach`, `_nearest_in`, `_nearest`, `_children_of`

## Uses

[BuildingCatalog](BuildingCatalog.md), [BuildingLayout](BuildingLayout.md)

## Used by

[BotPlayer](BotPlayer.md), [BuildController](BuildController.md), [Buildings](Buildings.md), [Hud](Hud.md)

## Tested by

[test_inspector](test_inspector.md), [test_network](test_network.md), [test_supply](test_supply.md)
