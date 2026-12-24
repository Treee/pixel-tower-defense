# Network

`game/network.gd` · extends `RefCounted`

The power field (DESIGN.md "Power grid", user, 2026-12-23: power field, no connection rule): the core and every built transmitter are relays, and each powers whatever stands within its link range, wherever it stands. Nothing has to lead back to the core: a building has power when a working relay is in reach. The only rule about distance is placement: a new building goes where a planned relay (the core, or a transmitter built or blueprint) reaches, so a base still creeps outward one transmitter at a time.

Pure data over a BuildingLayout, so it can be tested. Relays are bucketed by link_range cells so "the relays in reach" looks at the 3x3 cells round a point. rebuild() sorts them again (a building moved, a new link range); add_building / remove_building / relay_built / relay_lost change only what one placed, sold, finished or wrecked building touches.

## Properties

- `link_range: float = 24.0`: How far a relay reaches: to the buildings it powers, builds and repairs, and to where a new building may go.
- `core_position: Vector2 = Vector2.ZERO`
- `version: int = 0`: Goes up by one whenever the relays change, so callers can tell their cached views went stale.

## Constants

- `CORE: int = -2`: Relay id of the core (building slots are 0 and up).

Also: `NONE: int = -1`

## Methods

- `_init(core_at: Vector2 = Vector2.ZERO, reach: float = 24.0) -> void`
- `rebuild(layout: BuildingLayout) -> void`: Sorts every relay of *layout* into its buckets again.
- `add_building(layout: BuildingLayout, slot: int) -> void`: Adds *slot*, just placed in *layout*: a transmitter becomes a planned relay (and a relay, if built); anything else changes nothing here.
- `relay_built(slot: int) -> void`: The transmitter in *slot* finished: it relays from now on. Touches only its own cell, so finishing thousands of transmitters stays cheap (a rebuild scans every building).
- `relay_lost(slot: int) -> void`: The transmitter in *slot* was wrecked: it stays planned (a ruin is a blueprint) but no longer relays.
- `remove_building(slot: int) -> void`: Takes out *slot*. Call it before the layout forgets where the slot stood.
- `planned_anchor_at(at: Vector2) -> int`: The planned relay a new building at *at* would hang off: the nearest one in reach, or NONE (then nothing may be placed there).
- `nearest_planned_relay(at: Vector2) -> int`: The nearest planned relay at any distance (to show how far off a building out of reach is).
- `is_planned_linked(slot: int) -> bool`: Whether *slot* will have a relay in reach once every blueprint is built (a built transmitter always has: itself).
- `is_planned_relay(id: int) -> bool`: Whether *id* is a planned relay: the core or any transmitter, built or blueprint.
- `position_of(id: int) -> Vector2`: Where relay or building *id* stands (the core for CORE).
- `is_linked(slot: int) -> bool`: Whether *slot* has a relay in reach now (a built transmitter: itself).
- `is_relay(id: int) -> bool`: Whether *id* is a relay now: the core or a built transmitter.
- `relay_of(slot: int) -> int`: The relay *slot* hangs off: itself for a built transmitter, else the nearest relay in reach, or NONE.
- `carries_nothing(relay: int) -> bool`: Whether relay *relay* (built or blueprint) could move without leaving anything out of reach: every other building in its reach has another planned relay in reach too (a built transmitter needs none).
- `relays() -> Array[int]`: Every relay now: the core first, then the built transmitters.
- `relays_in_reach(at: Vector2) -> Array[int]`: The relays within link_range of *at* (in no particular order).

## Private methods

`_is_built_relay`, `_has`, `_cell_of`, `_insert`, `_erase`, `_in_reach`, `_nearest_in`

## Uses

[BuildingCatalog](BuildingCatalog.md), [BuildingLayout](BuildingLayout.md)

## Used by

[BotPlayer](BotPlayer.md), [BuildController](BuildController.md), [Buildings](Buildings.md), [Hud](Hud.md), [PowerLayer](PowerLayer.md)

## Tested by

[test_inspector](test_inspector.md), [test_network](test_network.md), [test_supply](test_supply.md)
