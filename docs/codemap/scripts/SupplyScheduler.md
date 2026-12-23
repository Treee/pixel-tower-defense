# SupplyScheduler

`game/supply_scheduler.gd` · extends `RefCounted`

Decides who gets the next packet of build power. Every relay (the core and each built transmitter) has its own mode and an ordered list of its connections (what hangs off it: buildings and further relays). A request is found by walking down from a relay:
- FIRST_COME: the oldest request anywhere below the relay goes first (ties: list order);
- ROUND_ROBIN: the relay serves its connections in list order, one packet per turn; a connection that is a relay passes the turn on to its own connections by its own mode. Pure data (no nodes), so it can be unit tested; Network provides the structure.

## Constants

`MODE_NAMES: Array[String] = ["First come", "Round robin"]`

## Enums

- `Mode { FIRST_COME, ROUND_ROBIN }`

## Methods

- `mode_of(relay: int) -> Mode`
- `set_mode(relay: int, mode: Mode) -> void`
- `toggle_mode(relay: int) -> void`
- `connections(relay: int, network: Network) -> Array[int]`: *relay*'s current connections in the player's order; new ones join at the end.
- `move_connection(relay: int, id: int, step: int, network: Network) -> void`: Moves *id* *step* places in *relay*'s list (negative: earlier).
- `pick(relay: int, network: Network, waiting: Dictionary[int, float]) -> int`: The building that gets the next packet among *relay* itself (a transmitter wanting repairs) and everything below it, or Network.NONE. *waiting*: building slot -> since when it has needed a packet (only slots that do).
- `served(slot: int, network: Network) -> void`: Records that *slot* was sent a packet: every relay above it moves its turn on.
- `forget(id: int) -> void`: Forgets a building that was sold (its mode and order if it was a relay).
- `index_key(network: Network) -> Vector2i`: Which numbering rank_of and span_of give now: it changes whenever they may.
- `rank_of(slot: int, network: Network) -> int`: *slot*'s place in pick order: the tree walked from the core, a relay before its connections and those in its list order, so among requests of the same age a First come relay picks the lower rank. -1 for a building not connected (and the core, never a target).
- `rank_count(network: Network) -> int`: How many ranks there are (every rank_of is below it).
- `span_of(relay: int, network: Network) -> Vector2i`: The ranks below *relay*: from x up to (not including) y; empty if it isn't connected.
- `all_first_come(relay: int, network: Network) -> bool`: Whether every relay from *relay* down is First come: then pick() is simply the oldest request in span_of(relay), ties to the lower rank (SupplyQueue picks that way, fast).

## Private methods

`_ordered`, `_pick_below`, `_candidate`, `_index`, `_number`

## Uses

[Network](Network.md)

## Used by

[Buildings](Buildings.md), [SupplyQueue](SupplyQueue.md)

## Tested by

[test_supply](test_supply.md), [test_supply_queue](test_supply_queue.md)
