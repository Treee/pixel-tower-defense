class_name MapSetup
extends RefCounted
## The map the next run starts on, picked in the debug map builder. A new map restarts the run
## (the scene reloads), and static variables outlive the reload, so main reads them in _ready.
## Empty values mean "as main.tscn says" (a fresh random cocoon map).

## Generator settings for the next map (null = the scene's preset).
static var terrain: TerrainSettings = null
## The next map's seed (-1 = random).
static var map_seed: int = -1
## Hollow radius around the core (negative = the scene's value).
static var hollow: float = -1.0
## A saved map to load instead of generating one ("" = none).
static var map_path: String = ""
## The run's seed for waves, nests and dens (-1 = random). Unlike map_seed it stays until
## cleared: scenario tests set it so every run rolls the same waves.
static var run_seed: int = -1


static func clear() -> void:
	terrain = null
	map_seed = -1
	hollow = -1.0
	map_path = ""
	run_seed = -1
