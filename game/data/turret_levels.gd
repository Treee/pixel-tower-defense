class_name TurretLevels
extends RefCounted
## Turret levels earned from XP: the damage a turret has dealt, capped at what each target had
## left (so overkill earns nothing). Tougher enemies have more HP, so they give more XP.
## Level n needs XP_BASE * (2^n - 1) XP; each level adds to damage (the mortar: blast size) and
## fire rate, on top of the upgrades. Mirrored in prototype/perf/shaders/turret_common.glslinc
## (the GPU applies the bonuses): keep them in sync.

const XP_BASE: float = 50.0
const MAX_LEVEL: int = 5
## Damage (mortar: blast size) added per level.
const LEVEL_DAMAGE: float = 0.1
## Fire rate added per level.
const LEVEL_RATE: float = 0.05


## The level a turret with [param xp] has reached.
static func level_of(xp: float) -> int:
	return mini(floori(log(maxf(xp, 0.0) / XP_BASE + 1.0) / log(2.0) + 1e-4), MAX_LEVEL)


## XP needed to reach [param level] (0 for level 0).
static func xp_for(level: int) -> float:
	return XP_BASE * (pow(2.0, level) - 1.0)


## Damage multiplier at [param level].
static func damage_scale(level: int) -> float:
	return 1.0 + LEVEL_DAMAGE * level


## Fire rate multiplier at [param level].
static func rate_scale(level: int) -> float:
	return 1.0 + LEVEL_RATE * level
