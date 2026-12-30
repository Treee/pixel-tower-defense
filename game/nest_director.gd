class_name NestDirector
extends Node
## Nests (user, 2026-12-15): the places waves stream out of. A run starts with a few nests out
## in the land beyond the cocoon, out of sight; each wave spawns around some of them (see
## WaveDirector.set_nests). Since 2026-12-17 (user) a nest can't be destroyed: it is a
## burrow, an exit of the horde's tunnels underground (the player sees "Burrow"), held rather
## than killed, so old ones keep surging later. The GPU ignores hits on it; the destroy path
## below (essence, nests_per_kill) is kept but no longer fires.
##
## The GPU owns the nests themselves (reserved agents, see GpuWorld.place_nest): this node asks
## for them, hears where they went and when they died ([method report]), and keeps the list.

## Asks the world to put nest [param slot] on the map near [param angle] (a direction from the
## core) with [param hp], [param size] px across and [param worth] rubble in its death drop.
signal nest_requested(slot: int, angle: float, hp: float, size: int, worth: float)
## Nest [param slot] was destroyed at [param at]; the player earns [param essence].
signal nest_destroyed(slot: int, at: Vector2, essence: int)
## The nests on the map changed: slot -> direction from the core (radians).
signal nests_changed(nests: Dictionary[int, float])
## The nests enemies can come out of changed: the placed nests with a path to the core
## (slot -> direction from the core). A nest sealed in its pocket is dormant (user, 2026-12-17).
signal sources_changed(nests: Dictionary[int, float])
## The nests' stream rates changed (slot -> multiplier of the stream, see rate_of): noise stirred
## them up or they calmed down.
signal rates_changed(rates: Dictionary[int, float])

## Most nests at once (GpuWorld.NEST_SLOTS).
const MAX_SLOTS: int = 8

@export_group("Difficulty")
## Nests when a run starts.
@export_range(1, 8) var start_nests: int = 2
## New nests grown for each one destroyed (fractions add up: 1.5 = one, then two, ...).
@export_range(0.0, 3.0, 0.25) var nests_per_kill: float = 1.5
## A new nest grows every this many waves (levels) on top (0 = none). Nests can't be destroyed
## any more, so this is how the pressure grows (user, 2026-12-17: new burrows open up every so often).
## In the cave world a new burrow waits sealed in its pocket until the player opens it; burrows
## never dig their own way out (user, 2026-12-17).
@export_range(0, 20) var grow_every_waves: int = 8
## Most nests on the map at once.
@export_range(1, 8) var max_nests: int = 8
@export_group("Noise")
## Noise (NoiseMap level in the nest's cell) that stirs a nest up fully.
@export var noise_full: float = 20.0
## Seconds a nest takes to go from quiet to fully stirred under full noise, and back once
## the noise is gone (it calms more slowly than it wakes).
@export var rise_seconds: float = 30.0
@export var fall_seconds: float = 90.0
## A nest's share of the stream: quiet_rate when no noise reaches it, up to stirred_rate when
## fully stirred (user, 2026-12-17: 0.5x to 3x).
@export var quiet_rate: float = 0.5
@export var stirred_rate: float = 3.0
@export_group("Nests")
## A nest's HP at wave 1's toughness; nests placed later scale with the wave's HP scale.
@export var base_hp: float = 400.0
## Pixels across.
@export var size: int = 11
## Rubble its death throws at wave 1's toughness (scales like its HP).
@export var worth: float = 150.0
## Essence for destroying one.
@export var essence_per_nest: int = 10
## Least angle (seen from the core) between a new nest and the others (and the one just
## destroyed).
@export var spacing_degrees: float = 50.0

## The core, to turn positions into directions.
var center: Vector2 = Vector2.ZERO
## Off, noise changes nothing: every nest streams at 1x (main's noise_on).
var hears_noise: bool = true
## The current wave's HP scale (main sets it each wave): new nests are this much tougher.
var hp_scale: float = 1.0

# Nests asked for or standing: slot -> direction from the core.
var _nests: Dictionary[int, float] = {}
# Where the standing ones are (only placed nests are in here).
var _positions: Dictionary[int, Vector2] = {}
# New nests owed but not grown yet (the fraction left of nests_per_kill).
var _carry: float = 0.0
## How stirred up each nest is, 0 (quiet) to 1 (see listen).
var _activity: Dictionary[int, float] = {}
# Nest slots with a path to the core (a bit per slot, GpuWorld.structures_open).
var _open: int = 0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


## Starts a run's nests: start_nests of them, spread out. Seeded so a run repeats.
func start(run_seed: int) -> void:
	_nests.clear()
	_positions.clear()
	_activity.clear()
	_open = 0
	_carry = 0.0
	_rng.seed = hash([run_seed, "nests"])
	for i: int in start_nests:
		_grow([])
	nests_changed.emit(placed())
	sources_changed.emit(sources())


## The nests on the map: slot -> direction from the core.
func placed() -> Dictionary[int, float]:
	var list: Dictionary[int, float] = {}
	for slot: int in _positions:
		list[slot] = _nests[slot]
	return list


## Nests on the map or on their way.
func count() -> int:
	return _nests.size()


## Where nest [param slot] stands (Vector2.INF if it isn't on the map).
func position_of(slot: int) -> Vector2:
	return _positions.get(slot, Vector2.INF)


## What the GPU says happened this tick: [param destroyed] has a bit per nest slot killed,
## [param placed_now] maps newly placed slots to their positions.
func report(destroyed: int, placed_now: Dictionary[int, Vector2]) -> void:
	for slot: int in placed_now:
		if _nests.has(slot):
			_positions[slot] = placed_now[slot]
			_nests[slot] = (placed_now[slot] - center).angle()
	for slot: int in MAX_SLOTS:
		if destroyed & (1 << slot) and _positions.has(slot):
			_destroy(slot)
	nests_changed.emit(placed())
	sources_changed.emit(sources())


## Which structures have a path to the core (a bit per structure slot; nests are the first
## MAX_SLOTS bits, see GpuWorld.structures_open).
func set_open(open: int) -> void:
	var nests: int = open & ((1 << MAX_SLOTS) - 1)
	if nests != _open:
		_open = nests
		sources_changed.emit(sources())


## Whether nest [param slot] has a path to the core (false while sealed in its pocket).
func is_open(slot: int) -> bool:
	return _open & (1 << slot) != 0


## The placed nests enemies can come out of: those with a path to the core.
func sources() -> Dictionary[int, float]:
	var list: Dictionary[int, float] = {}
	for slot: int in _positions:
		if is_open(slot):
			list[slot] = _nests[slot]
	return list


## Lets [param seconds] pass under [param noise]: each nest's activity moves toward the noise in
## its cell (as a share of noise_full), rising over rise_seconds and falling over fall_seconds.
func listen(noise: NoiseMap, seconds: float) -> void:
	if _positions.is_empty() or not hears_noise:
		return
	for slot: int in _positions:
		var target: float = clampf(noise.level_at(_positions[slot]) / maxf(noise_full, 0.001), 0.0, 1.0)
		_activity[slot] = approach(_activity.get(slot, 0.0), target, seconds, rise_seconds, fall_seconds)
	rates_changed.emit(rates())


## [param current] moved toward [param target] for [param seconds]: up by 1 / rise per second,
## down by 1 / fall per second, never past it.
static func approach(current: float, target: float, seconds: float, rise: float, fall: float) -> float:
	if target > current:
		return minf(current + seconds / maxf(rise, 0.001), target)
	return maxf(current - seconds / maxf(fall, 0.001), target)


## How stirred up nest [param slot] is, 0 to 1.
func activity_of(slot: int) -> float:
	return _activity.get(slot, 0.0)


## Nest [param slot]'s share of the stream: quiet_rate to stirred_rate by its activity (1 when it
## doesn't hear noise).
func rate_of(slot: int) -> float:
	if not hears_noise:
		return 1.0
	return lerpf(quiet_rate, stirred_rate, activity_of(slot))


## Every placed nest's rate_of.
func rates() -> Dictionary[int, float]:
	var list: Dictionary[int, float] = {}
	for slot: int in _positions:
		list[slot] = rate_of(slot)
	return list


## The nest whose body covers [param at] (world px, with [param pad] px to spare), or -1.
func nest_at(at: Vector2, pad: float = 1.0) -> int:
	for slot: int in _positions:
		if _positions[slot].distance_to(at) <= size * 0.5 + pad:
			return slot
	return -1


## A wave began: every grow_every_waves waves a new nest grows.
func on_wave_started(number: int) -> void:
	if grow_every_waves > 0 and number % grow_every_waves == 0:
		_grow([])


func _destroy(slot: int) -> void:
	var at: Vector2 = _positions[slot]
	var angle: float = _nests[slot]
	_positions.erase(slot)
	_nests.erase(slot)
	_activity.erase(slot)
	nest_destroyed.emit(slot, at, essence_per_nest)
	_carry += nests_per_kill
	while _carry >= 1.0:
		_carry -= 1.0
		_grow([angle])


# Asks for a new nest in a free slot (none past max_nests), away from the others and from
# [param avoid]. Returns the slot, -1 when full.
func _grow(avoid: Array[float]) -> int:
	if _nests.size() >= mini(max_nests, MAX_SLOTS):
		return -1
	var slot: int = 0
	while _nests.has(slot):
		slot += 1
	var angle: float = pick_angle(avoid)
	_nests[slot] = angle
	nest_requested.emit(slot, angle, base_hp * hp_scale, size, worth * hp_scale)
	return slot


## A direction at least spacing_degrees from every nest and from [param avoid] (the best of
## 100 random tries if none fits).
func pick_angle(avoid: Array[float]) -> float:
	var taken: Array[float] = avoid.duplicate()
	taken.append_array(_nests.values())
	var spacing: float = deg_to_rad(spacing_degrees)
	var best: float = 0.0
	var best_gap: float = -1.0
	for i: int in 100:
		var angle: float = _rng.randf_range(-PI, PI)
		var gap: float = TAU
		for other: float in taken:
			gap = minf(gap, absf(angle_difference(angle, other)))
		if gap >= spacing:
			return angle
		if gap > best_gap:
			best_gap = gap
			best = angle
	return best
