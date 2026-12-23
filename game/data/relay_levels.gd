class_name RelayLevels
extends RefCounted
## Transmitter levels earned by building (DESIGN.md "Power grid", 2026-12-23): a transmitter
## gains 1 XP for every point of build power it puts into repairs and blueprints in its reach,
## so the transmitters at the busiest fronts level up first. Each level raises its build rate
## (see Buildings.transmitter_level_bonus). Level n needs XP_BASE * (2^n - 1) XP.

const XP_BASE: float = 500.0
const MAX_LEVEL: int = 5


## The level a transmitter with [param xp] has reached.
static func level_of(xp: float) -> int:
	return mini(floori(log(maxf(xp, 0.0) / XP_BASE + 1.0) / log(2.0) + 1e-4), MAX_LEVEL)


## XP needed to reach [param level] (0 for level 0).
static func xp_for(level: int) -> float:
	return XP_BASE * (pow(2.0, level) - 1.0)


## Build rate multiplier at [param level], with [param per_level] added per level.
static func build_scale(level: int, per_level: float) -> float:
	return 1.0 + per_level * level
