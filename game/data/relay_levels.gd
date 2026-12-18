class_name RelayLevels
extends RefCounted
## Transmitter levels earned by moving packets: a transmitter gains 1 XP for every packet that
## enters a link at either of its ends, so the trunks that carry the most level up first.
## Each level widens every link touching that transmitter (see LinkGate.set_node_scale), on top
## of the Link capacity upgrade. Level n needs XP_BASE * (2^n - 1) XP.

const XP_BASE: float = 500.0
const MAX_LEVEL: int = 5
## Link capacity added per level (level 5 = double).
const LEVEL_CAPACITY: float = 0.2


## The level a transmitter with [param xp] has reached.
static func level_of(xp: float) -> int:
	return mini(floori(log(maxf(xp, 0.0) / XP_BASE + 1.0) / log(2.0) + 1e-4), MAX_LEVEL)


## XP needed to reach [param level] (0 for level 0).
static func xp_for(level: int) -> float:
	return XP_BASE * (pow(2.0, level) - 1.0)


## Link capacity multiplier at [param level].
static func capacity_scale(level: int) -> float:
	return 1.0 + LEVEL_CAPACITY * level
