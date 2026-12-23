# LinkGate

`game/link_gate.gd` · extends `RefCounted`

Link capacity for the supply network: each link lets at most `capacity` packets per second in, per direction. A packet that finds its next link busy waits at the relay until the link frees up. Links are named by their two end points, so moved buildings simply start new links. It also measures how busy each link is (see load), for drawing. Pure data, so it can be tested.

## Properties

- `capacity: float = 4.0`: Packets per second one link lets in, per direction (0 = unlimited).

## Constants

- `LOAD_MEMORY: float = 2.0`: Seconds over which the load meter forgets old packets (an exponential average).

Also: `CATCH_UP: float = 0.25`, `IDLE_SLACK: float = 0.05`

## Methods

- `_init(packets_per_second: float = 4.0) -> void`
- `is_free(from: Vector2, to: Vector2, now: float) -> bool`: True when a packet could enter the link from *from* to *to* at *now*.
- `try_enter(from: Vector2, to: Vector2, now: float) -> bool`: Lets a packet into the link if it is free, and returns whether it did.
- `load(from: Vector2, to: Vector2, now: float) -> float`: How busy the link from *from* to *to* has been lately: packets per second over capacity, 0 (idle) to 1 (full). An unlimited link reads 0.
- `capacity_of(from: Vector2, to: Vector2) -> float`: Packets per second the link from *from* to *to* lets in: the base capacity, widened by the larger node scale of its two ends.
- `set_node_scale(point: Vector2, scale: float) -> void`: Widens every link touching *point* by *scale* (1 = no change).
- `clear_node_scales() -> void`: Forgets every node scale (before setting them again after the network changed).
- `forget_idle(now: float) -> void`: Drops links that have been idle since before *now*, so the record stays small.

## Private methods

`_rate_at`, `_key`

## Used by

[Buildings](Buildings.md)

## Tested by

[test_bot](test_bot.md), [test_link_gate](test_link_gate.md)
