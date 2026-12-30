# NestDirector

`game/nest_director.gd` · extends `Node`

Nests (user, 2026-12-15): the places waves stream out of. A run starts with a few nests out in the land beyond the cocoon, out of sight; each wave spawns around some of them (see WaveDirector.set_nests). Since 2026-12-17 (user) a nest can't be destroyed: it is a burrow, an exit of the horde's tunnels underground (the player sees "Burrow"), held rather than killed, so old ones keep surging later. The GPU ignores hits on it; the destroy path below (essence, nests_per_kill) is kept but no longer fires.

The GPU owns the nests themselves (reserved agents, see GpuWorld.place_nest): this node asks for them, hears where they went and when they died (`report()`), and keeps the list.

## Signals

- `nest_requested(slot: int, angle: float, hp: float, size: int, worth: float)`: Asks the world to put nest *slot* on the map near *angle* (a direction from the core) with *hp*, *size* px across and *worth* rubble in its death drop.
- `nest_destroyed(slot: int, at: Vector2, essence: int)`: Nest *slot* was destroyed at *at*; the player earns *essence*.
- `nests_changed(nests: Dictionary[int, float])`: The nests on the map changed: slot -> direction from the core (radians).
- `sources_changed(nests: Dictionary[int, float])`: The nests enemies can come out of changed: the placed nests with a path to the core (slot -> direction from the core). A nest sealed in its pocket is dormant (user, 2026-12-17).
- `rates_changed(rates: Dictionary[int, float])`: The nests' stream rates changed (slot -> multiplier of the stream, see rate_of): noise stirred them up or they calmed down.

## Properties

- `@export_range(1, 8) start_nests: int = 2`: Nests when a run starts.
- `@export_range(0.0, 3.0, 0.25) nests_per_kill: float = 1.5`: New nests grown for each one destroyed (fractions add up: 1.5 = one, then two, ...).
- `@export_range(0, 20) grow_every_waves: int = 8`: A new nest grows every this many waves (levels) on top (0 = none). Nests can't be destroyed any more, so this is how the pressure grows (user, 2026-12-17: new burrows open up every so often). In the cave world a new burrow waits sealed in its pocket until the player opens it; burrows never dig their own way out (user, 2026-12-17).
- `@export_range(1, 8) max_nests: int = 8`: Most nests on the map at once.
- `@export noise_full: float = 20.0`: Noise (NoiseMap level in the nest's cell) that stirs a nest up fully.
- `@export rise_seconds: float = 30.0`: Seconds a nest takes to go from quiet to fully stirred under full noise, and back once the noise is gone (it calms more slowly than it wakes).
- `@export fall_seconds: float = 90.0`
- `@export quiet_rate: float = 0.5`: A nest's share of the stream: quiet_rate when no noise reaches it, up to stirred_rate when fully stirred (user, 2026-12-17: 0.5x to 3x).
- `@export stirred_rate: float = 3.0`
- `@export base_hp: float = 400.0`: A nest's HP at wave 1's toughness; nests placed later scale with the wave's HP scale.
- `@export size: int = 11`: Pixels across.
- `@export worth: float = 150.0`: Rubble its death throws at wave 1's toughness (scales like its HP).
- `@export essence_per_nest: int = 10`: Essence for destroying one.
- `@export spacing_degrees: float = 50.0`: Least angle (seen from the core) between a new nest and the others (and the one just destroyed).
- `center: Vector2 = Vector2.ZERO`: The core, to turn positions into directions.
- `hears_noise: bool = true`: Off, noise changes nothing: every nest streams at 1x (main's noise_on).
- `hp_scale: float = 1.0`: The current wave's HP scale (main sets it each wave): new nests are this much tougher.

## Constants

- `MAX_SLOTS: int = 8`: Most nests at once (GpuWorld.NEST_SLOTS).

## Methods

- `start(run_seed: int) -> void`: Starts a run's nests: start_nests of them, spread out. Seeded so a run repeats.
- `placed() -> Dictionary[int, float]`: The nests on the map: slot -> direction from the core.
- `count() -> int`: Nests on the map or on their way.
- `position_of(slot: int) -> Vector2`: Where nest *slot* stands (Vector2.INF if it isn't on the map).
- `report(destroyed: int, placed_now: Dictionary[int, Vector2]) -> void`: What the GPU says happened this tick: *destroyed* has a bit per nest slot killed, *placed_now* maps newly placed slots to their positions.
- `set_open(open: int) -> void`: Which structures have a path to the core (a bit per structure slot; nests are the first MAX_SLOTS bits, see GpuWorld.structures_open).
- `is_open(slot: int) -> bool`: Whether nest *slot* has a path to the core (false while sealed in its pocket).
- `sources() -> Dictionary[int, float]`: The placed nests enemies can come out of: those with a path to the core.
- `listen(noise: NoiseMap, seconds: float) -> void`: Lets *seconds* pass under *noise*: each nest's activity moves toward the noise in its cell (as a share of noise_full), rising over rise_seconds and falling over fall_seconds.
- `static approach(current: float, target: float, seconds: float, rise: float, fall: float) -> float`: *current* moved toward *target* for *seconds*: up by 1 / rise per second, down by 1 / fall per second, never past it.
- `activity_of(slot: int) -> float`: How stirred up nest *slot* is, 0 to 1.
- `rate_of(slot: int) -> float`: Nest *slot*'s share of the stream: quiet_rate to stirred_rate by its activity (1 when it doesn't hear noise).
- `rates() -> Dictionary[int, float]`: Every placed nest's rate_of.
- `nest_at(at: Vector2, pad: float = 1.0) -> int`: The nest whose body covers *at* (world px, with *pad* px to spare), or -1.
- `on_wave_started(number: int) -> void`: A wave began: every grow_every_waves waves a new nest grows.
- `pick_angle(avoid: Array[float]) -> float`: A direction at least spacing_degrees from every nest and from *avoid* (the best of 100 random tries if none fits).

## Private methods

`_destroy`, `_grow`

## In scenes and resources

- `game/main.tscn` node `NestDirector` (Node)

## Uses

[NoiseMap](NoiseMap.md)

## Used by

[Main](Main.md)

## Tested by

[bench_overlay_scenarios](bench_overlay_scenarios.md), [test_nests](test_nests.md), [test_noise](test_noise.md), [test_surface_scenarios](test_surface_scenarios.md)
