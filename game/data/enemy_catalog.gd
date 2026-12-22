class_name EnemyCatalog
extends RefCounted
## Enemy kinds (base bodies) and their base numbers. Each wave's enemies are variants of these
## (EnemyVariant: size, element, affixes), uploaded to the GPU as a table (GpuWorld.set_variants);
## the GPU keeps only a fallback table of plain kinds for the perf scene.

const SWARM: int = 0
const MULTIPIXEL: int = 1
const DIGGER: int = 2
const FLYER: int = 3

const NAMES: Array[String] = ["Swarm", "Multipixel", "Digger", "Flyer"]
## HP at wave 1, before the wave's HP scale.
const MAX_HP: Array[float] = [1.0, 3.0, 8.0, 2.0]
## Body size in pixels (a square).
const SIZES: Array[int] = [1, 2, 3, 2]
## Pixels per second at agent speed scale 1.
const SPEEDS: Array[float] = [40.0, 28.0, 14.0, 32.0]
## Damage to the core when one gets there.
const CORE_DAMAGE: Array[int] = [1, 2, 5, 2]
## Rubble a kill is worth at wave 1 (thrown onto the ground for transmitters to pick up); it grows
## with the wave's HP scale (see WavePlan.salvage_of).
const SALVAGE: Array[float] = [1.0, 3.0, 8.0, 2.0]
## Chance that a kill also drops one ore bit on the ground (mirrored in agents.glsl
## as ORE_DROP). Kills by any means count, but not enemies that reach the core.
const ORE_DROP: Array[float] = [0.05, 0.15, 0.4, 0.1]
## Damage per second to a building a ground enemy is pressed against, at wave 1 (it grows with
## the square root of the wave's HP scale; see EnemyVariant.bite). Flyers fly over buildings.
const BITE: Array[float] = [0.5, 1.5, 4.0, 0.0]
const COLORS: Array[Color] = [
	Color(0.95, 0.2, 0.2), Color(0.85, 0.3, 0.75), Color(0.75, 0.45, 0.1), Color(1.0, 0.92, 0.5),
]
const DESCRIPTIONS: Array[String] = [
	"1 px, fast, comes in numbers",
	"2 px, sturdier",
	"3 px, slow, chews through rock and walls quickly, immune to poison",
	"2 px, flies over terrain and ignores the tunnels",
]


static func count() -> int:
	return NAMES.size()
