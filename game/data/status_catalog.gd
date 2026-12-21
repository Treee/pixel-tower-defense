class_name StatusCatalog
extends RefCounted
## Statuses an enemy can carry (user, 2026-12-21; build order step 2). The GPU keeps a timer per
## status per enemy (`ST_*` in shaders/common.glslinc, same ids; effects in agents.glsl, sources
## in turrets.glsl). Shown on the enemy card and read by tests through ProbeResult.

const WET: int = 0
const BURNING: int = 1
const CHILLED: int = 2
const FROZEN: int = 3
const CORRODED: int = 4
const POISONED: int = 5

const NAMES: Array[String] = ["Wet", "Burning", "Chilled", "Frozen", "Corroded", "Poisoned"]
## Mirrored from ST_TINT in agents.glsl.
const COLORS: Array[Color] = [
	Color(0.3, 0.55, 1.0), Color(1.0, 0.45, 0.1), Color(0.65, 0.85, 1.0), Color(0.9, 0.97, 1.0),
	Color(0.75, 0.9, 0.2), Color(0.6, 0.25, 0.8),
]
const DESCRIPTIONS: Array[String] = [
	"Can't burn; frost freezes it, lightning hits it harder",
	"Loses HP over time",
	"Moves at half speed",
	"Can't move (bosses are only chilled)",
	"Takes 25% more damage",
	"Loses HP over time",
]


static func count() -> int:
	return NAMES.size()


## Names of the statuses set in [param bits] (bit k = status k), in id order.
static func names_of(bits: int) -> PackedStringArray:
	var names: PackedStringArray = PackedStringArray()
	for status: int in count():
		if bits & (1 << status):
			names.append(NAMES[status])
	return names
