# TurretLevels

`game/data/turret_levels.gd` · extends `RefCounted`

Turret levels earned from XP: the damage a turret has dealt, capped at what each target had left (so overkill earns nothing). Tougher enemies have more HP, so they give more XP. Level n needs XP_BASE * (2^n - 1) XP; each level adds to damage (the mortar: blast size) and fire rate, on top of the upgrades. Mirrored in prototype/perf/shaders/turret_common.glslinc (the GPU applies the bonuses): keep them in sync.

## Constants

- `LEVEL_DAMAGE: float = 0.1`: Damage (mortar: blast size) added per level.
- `LEVEL_RATE: float = 0.05`: Fire rate added per level.

Also: `XP_BASE: float = 50.0`, `MAX_LEVEL: int = 5`

## Methods

- `static level_of(xp: float) -> int`: The level a turret with *xp* has reached.
- `static xp_for(level: int) -> float`: XP needed to reach *level* (0 for level 0).
- `static damage_scale(level: int) -> float`: Damage multiplier at *level*.
- `static rate_scale(level: int) -> float`: Fire rate multiplier at *level*.

## Used by

[Buildings](Buildings.md)

## Tested by

[test_turret_levels](test_turret_levels.md)
