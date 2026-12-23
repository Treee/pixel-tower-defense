# RelayLevels

`game/data/relay_levels.gd` · extends `RefCounted`

Transmitter levels earned by building (DESIGN.md "Power grid", 2026-12-23): a transmitter gains 1 XP for every point of build power it puts into repairs and blueprints in its reach, so the transmitters at the busiest fronts level up first. Each level raises its build rate (see Buildings.transmitter_level_bonus). Level n needs XP_BASE * (2^n - 1) XP.

## Constants

`XP_BASE: float = 500.0`, `MAX_LEVEL: int = 5`

## Methods

- `static level_of(xp: float) -> int`: The level a transmitter with *xp* has reached.
- `static xp_for(level: int) -> float`: XP needed to reach *level* (0 for level 0).
- `static build_scale(level: int, per_level: float) -> float`: Build rate multiplier at *level*, with *per_level* added per level.

## Used by

[Buildings](Buildings.md)

## Tested by

[test_relay_levels](test_relay_levels.md), [test_supply](test_supply.md)
