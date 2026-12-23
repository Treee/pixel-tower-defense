# RelayLevels

`game/data/relay_levels.gd` · extends `RefCounted`

Transmitter levels earned by moving packets: a transmitter gains 1 XP for every packet that enters a link at either of its ends, so the trunks that carry the most level up first. Each level widens every link touching that transmitter (see LinkGate.set_node_scale), on top of the Link capacity upgrade. Level n needs XP_BASE * (2^n - 1) XP.

## Constants

- `LEVEL_CAPACITY: float = 0.2`: Link capacity added per level (level 5 = double).

Also: `XP_BASE: float = 500.0`, `MAX_LEVEL: int = 5`

## Methods

- `static level_of(xp: float) -> int`: The level a transmitter with *xp* has reached.
- `static xp_for(level: int) -> float`: XP needed to reach *level* (0 for level 0).
- `static capacity_scale(level: int) -> float`: Link capacity multiplier at *level*.

## Used by

[Buildings](Buildings.md)

## Tested by

[test_relay_levels](test_relay_levels.md), [test_supply](test_supply.md)
