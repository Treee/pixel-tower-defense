class_name WaveDirector
extends Node
## Runs the wave loop: a build break, then a wave that spawns over a few seconds, and the
## next break once every enemy of the wave is gone. Each wave follows a WavePlan made ahead
## of time ([method plan_for]), so the coming wave can be shown as a forecast.
##
## Difficulty: enemy count and HP both grow by a factor per wave (easing after
## taper_from_wave). Each kind's enemies come as rolled variants (size, element, affixes;
## see [method roll_variants]); tougher variants come in fewer, so a wave's total HP stays on
## the curve.
##
## Stream mode (the surface and cave worlds) has no breaks: enemies come as one continuous flow
## that builds up over the run (DESIGN.md "Enemy flow"; see [method flow_at]). The level still sets
## how tough they are, which kinds come and the bosses, but not how many.

signal break_started(seconds: float)
signal wave_started(plan: WavePlan)
## The next wave's plan is known (sent when a run starts and whenever a wave starts).
signal forecast_changed(plan: WavePlan)
## Ask the world to spawn more enemies now: how many of each of the current plan's variants.
signal spawn_requested(counts: Array[int])
signal enemies_remaining_changed(remaining: int)
## Stream mode: a surge of about [param count] enemies starts in [param seconds], from
## [param angle] (a direction from the core; NAN when there are no nests).
signal surge_warned(seconds: float, count: int, angle: float)
## Stream mode with nests: the spawns that follow come out of nest [param nest] (at direction
## [param angle]). Sent before each spawn_requested.
signal stream_site_chosen(angle: float, nest: int)
## Stream mode: a surge started, [param count] enemies over surge_seconds.
signal surge_started(count: int)
## Stream mode: a rest started: no enemies for [param seconds].
signal rest_started(seconds: float)

## STREAM: no breaks; enemies come all the time (flow_at), the level rising every
## stream_level_seconds, with surges on top.
enum Phase { BREAK, WAVE, STOPPED, STREAM }

@export var first_break_seconds: float = 20.0
@export var break_seconds: float = 12.0
@export var spawn_seconds: float = 8.0
@export_group("Difficulty")
## Enemies in wave 1.
@export var base_enemies: int = 20
## Each wave brings this many times the enemies of the one before (until the taper starts).
@export var count_growth: float = 1.25
## Each wave's enemies have this many times the HP of the one before (until the taper starts).
@export var hp_growth: float = 1.15
## From this wave on, the growth per wave eases toward the late values below, so long runs
## stay possible: the gap left shrinks by the taper factor every wave.
@export var taper_from_wave: int = 8
## Growth per wave the taper eases toward: mostly more enemies, barely tougher ones.
@export var late_count_growth: float = 1.06
@export var late_hp_growth: float = 1.02
## Share of the extra growth kept each wave after the taper starts (lower = eases faster).
@export_range(0.0, 1.0) var count_taper: float = 0.9
@export_range(0.0, 1.0) var hp_taper: float = 0.75
## First wave with diggers / flyers in the mix. Waves 1-10 bring only standard enemies (plain
## smalls and multipixels; user, 2026-12-17: time to get ready before anything crazy), so every
## special kind and roll below starts at 11 or later, still one at a time.
@export var digger_from_wave: int = 11
@export var flyer_from_wave: int = 13
## Off: nothing bigger than 1 px in waves or den hordes but bosses (user, 2026-12-22: the horde
## is single pixels, multipixels are for bosses and rare spawns): no Multipixel kind (its share
## goes to the swarm), no grown bodies, and diggers and flyers come plain (horde stacks).
@export var multipixels: bool = false
@export_group("Variants")
## A kind with at least this many enemies in a wave splits into two variants.
@export var split_from_count: int = 16
## From this wave on, a variant may roll an element; the chance grows per wave up to the max.
@export var element_from_wave: int = 12
@export var element_chance_per_wave: float = 0.1
@export var element_chance_max: float = 0.6
## From this wave on, a variant may grow a pixel (and again with the same chance).
@export var grow_from_wave: int = 13
@export var grow_chance_per_wave: float = 0.08
@export var grow_chance_max: float = 0.5
## From these waves on, a variant may roll Fast / Tough.
@export var fast_from_wave: int = 14
@export var tough_from_wave: int = 15
@export var affix_chance_per_wave: float = 0.05
@export var affix_chance_max: float = 0.3
## Sapper (ground kinds only): from this wave, chance per wave and most.
@export var sapper_from_wave: int = 16
@export var sapper_chance_per_wave: float = 0.04
@export var sapper_chance_max: float = 0.3
## Boss ladder (user, 2026-12-22): a medium boss every boss_every waves from boss_from_wave,
## and a big boss every big_boss_every waves in place of that wave's medium one. 0 = none.
@export var boss_from_wave: int = 10
@export var boss_every: int = 5
@export var big_boss_every: int = 25
## Bosses test the player's power (user, 2026-12-22: a fixed curve, not the player's measured
## DPS): a boss's HP is this many seconds of the expected base's whole turret damage per second
## at its wave (expected_dps). Only part of a base reaches a boss's path, so it lives far longer.
@export var boss_seconds: float = 3.0
@export var big_boss_seconds: float = 10.0
## The expected base's total turret DPS on a first run (no tech points) at the waves in
## power_waves, growing evenly (exponentially) in between and past the last at the last
## stretch's rate. Claude's first guess (2026-12-22): ~35 turrets at W10, ~150 at W25 and ~400
## at W50 at 4 DPS each, upgrades ×1.3 / ×2.5 / ×4.
@export var power_waves: PackedInt32Array = [1, 10, 25, 50]
@export var power_dps: PackedFloat32Array = [8.0, 180.0, 1500.0, 6400.0]
## Body size: a medium boss starts at boss_size px and grows boss_growth px every 10 waves; a big
## boss at big_boss_size, big_boss_growth px more each. Size sets speed and crush, not HP.
@export var boss_size: int = 7
@export var boss_growth: int = 1
@export var big_boss_size: int = 13
@export var big_boss_growth: int = 2
## Pixels per second (user, 2026-12-22: slow bosses down, so the turrets along their path get
## longer at them; a 7 px boss walked ~10.5 px/s by its size). Size no longer sets their speed.
@export var boss_speed: float = 4.0
@export var big_boss_speed: float = 3.0
## Stream mode: how long past its boss level a living wave boss still holds the surge clock
## (user, 2026-12-23: a stuck boss held surges for good).
@export var boss_hold_seconds: float = 60.0
## Essence a wave boss spills as shards when it dies (user, 2026-12-22: bosses give essence;
## Core repair's first level costs 5): a medium boss boss_essence plus boss_essence_growth for
## each medium boss before it, a big boss big_boss_essence.
@export var boss_essence: int = 5
@export var boss_essence_growth: int = 1
@export var big_boss_essence: int = 20
@export_group("Spawn sites")
## A wave comes from 1 site until this wave, then from 1 to max_sites.
@export var multi_site_from_wave: int = 4
@export_range(1, 3) var max_sites: int = 3
## Least angle between two sites of one wave.
@export var site_spacing_degrees: float = 60.0
@export_group("")
## A wave counts as cleared only after no enemy has been alive for this long (the GPU
## counters arrive a frame or two late).
@export var clear_delay: float = 0.5
## Once everything has spawned, the next break starts after this long even if stragglers
## are still alive (they keep coming)...
@export var wave_timeout: float = 45.0
## ...plus this much per enemy in the wave, up to wave_timeout_max (user, 2026-12-15: bigger
## waves need more time to be beaten before the next one comes; see timeout_for).
@export var timeout_per_enemy: float = 0.06
@export var wave_timeout_max: float = 120.0
@export_group("Stream")
## The first break in stream mode: short, so the trickle starts almost at once (user, 2026-12-30).
@export var stream_break_seconds: float = 5.0
## The flow (user, 2026-12-30; DESIGN.md "Enemy flow"): how many enemies come per second at each of
## these minutes of the run, growing evenly (by a factor) in between. In all about 2.7k by minute
## 10, 13k by 20 and 51k by 30. It starts as strong as level 7 first was (user, after playing). Minutes go up; both lists are the same length.
@export var flow_minutes: PackedFloat32Array = [0.0, 10.0, 20.0, 30.0]
@export var flow_per_second: PackedFloat32Array = [2.8, 7.0, 33.0, 110.0]
## Past the last point the flow grows by this factor every minute.
@export var flow_late_growth: float = 1.06
## Every front past the first brings this share of the flow on top (user, 2026-12-30: a front adds
## enemies, it doesn't split them).
@export var extra_front_share: float = 0.5
## The level (the wave number in stream mode) rises by one every this many seconds.
@export var stream_level_seconds: float = 60.0
## Seconds between surges (picked at random in this range).
@export var surge_gap_min: float = 150.0
@export var surge_gap_max: float = 270.0
## A surge brings surge_size() times curve_count(wave) enemies on top of the stream. The wave counts
## and the run's kills add a part that levels off (user, 2026-12-23: a strong base isn't
## punished without end for its kills): surge_size_base + surge_size_per_wave × wave +
## surge_kill_bonus × kills / (kills + surge_kill_half), at most surge_size_max (user, 5x).
## About 1.2x at W9, 1.7x at W13, 2.3x at W17 (~1,600 kills), 3.2x at W22 (~7,000 kills)...
@export var surge_size_base: float = 0.5
@export var surge_size_per_wave: float = 0.05
## The most the kills can add, and the kills at which they add half of it.
@export var surge_kill_bonus: float = 2.0
@export var surge_kill_half: float = 2000.0
@export var surge_size_max: float = 5.0
## ...over this many seconds, announced this long before.
@export var surge_seconds: float = 20.0
@export var surge_warning: float = 20.0
## Chance per level that a rest follows: no enemies for rest_seconds. Off since the flow is
## continuous (user, 2026-12-30).
@export_range(0.0, 1.0) var rest_chance: float = 0.0
@export var rest_seconds: float = 40.0

## Stream mode is kept across restarts (a static survives the scene reload).
static var keep_stream: bool = false

## Stream mode: enemies only come out of nests (set_nests: the ones with a path to the core).
## In the closed underground world nothing else is out there, so while every nest is sealed no
## enemies come and the surge clock waits, but the level still rises (user, 2026-12-17: time
## presses from the start). Opening a pocket after levels have passed while sealed starts a
## surge from it at once (only if a whole level passed sealed): the nests built up behind the rock.
var sources_only: bool = false
## Stream mode: levels began while every nest was sealed and nothing has poured out yet.
var sealed_levels: int = 0
## The nests are fronts on the map's edge (FrontDirector, the surface world): every one of them
## sends enemies all the time, and each adds to the flow (flow_scale).
var fronts: bool = false

var wave: int = 0
var phase: Phase = Phase.BREAK
## Debug sandbox mode (see set_sandbox).
var sandbox: bool = false
## The wave being fought (or the last one), null before wave 1.
var current_plan: WavePlan = null
## Seconds since the current wave started.
var elapsed: float = 0.0

var _break_left: float = 0.0
## Variants (indices into the plan's variants) still to spawn this wave, in spawn order
## (shuffled, so they come in mixed).
var _queue: Array[int] = []
var _spawn_rate: float = 0.0
var _spawn_carry: float = 0.0
var _alive: int = 0
var _empty_time: float = 0.0
var _since_spawned: float = 0.0
var _last_remaining: int = -1
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
## Seeds every wave's variant rolls, so a plan is the same each time it is made.
var run_seed: int = 0
## The nests on the map (slot -> direction from the core; see NestDirector): waves come from
## them while any stand.
var nests: Dictionary[int, float] = {}
## Stream mode on (see set_stream).
var stream: bool = false
## A wave boss is alive in the world (the owner sets it from GpuWorld.wave_boss_alive): the
## surge clock waits (surge_held), for at most boss_hold_seconds after its boss level.
var boss_alive: bool = false
## Enemies killed this run (the owner adds them, add_kills): surges grow with them.
var kills: int = 0
# The running surge's size, fixed when it was announced.
var _surge_scale: float = 0.0
# Seconds the surge clock has waited for a living boss past its boss level.
var _boss_held_for: float = 0.0

# Stream mode: seconds left in this level, until the next surge (its warning included), of
# the surge running and of a rest; spawns owed; cumulative variant weights of the level's plan
# (bosses left out: they come once, when the level starts).
var _level_left: float = 0.0
var _surge_in: float = 0.0
var _surge_left: float = 0.0
var _surge_warned: bool = false
var _rest_left: float = 0.0
var _stream_carry: float = 0.0
var _weights: PackedInt32Array = []
## Stream mode: each nest's share of the stream (slot -> multiplier, NestDirector.rates: noise
## stirs nests up); nests missing here stream at 1x. The surge comes from _surge_nest.
var nest_rates: Dictionary[int, float] = {}
var _surge_nest: int = -1


## Starts the run: the first break, then waves. [param fixed_seed] fixes every roll of the run (waves,
## nests, dens); negative picks a random one.
## [param skipped] waves count as over (the tech tree's Head start): the first break is as much
## longer as their breaks were, to spend what they gave.
## [param streams]: the map runs in stream mode (else only if it was kept on, keep_stream).
func start(fixed_seed: int = -1, skipped: int = 0, streams: bool = false) -> void:
	stream = streams or keep_stream # First: plans count their enemies by it.
	wave = skipped
	current_plan = null
	sealed_levels = 0
	kills = 0
	if fixed_seed >= 0:
		run_seed = fixed_seed
	else:
		_rng.randomize()
		run_seed = _rng.randi()
	forecast_changed.emit(plan_for(wave + 1))
	_begin_break((stream_break_seconds if stream else first_break_seconds) + break_seconds * skipped)


func stop() -> void:
	phase = Phase.STOPPED


## Debug sandbox: no automatic waves while on (spawns come from the spawn controller). Off
## again, the next wave's break starts (or the stream goes on).
func set_sandbox(on: bool) -> void:
	sandbox = on
	if on:
		_queue.clear()
		phase = Phase.STOPPED
	elif phase == Phase.STOPPED:
		_resume()


## Stream mode: no breaks; enemies stream in all the time, the
## level rising every stream_level_seconds, surges on top. Kept across restarts.
## Off again, the next break starts. The first break of a run still happens (time to build).
func set_stream(on: bool) -> void:
	stream = on
	keep_stream = on
	if on:
		_queue.clear()
		if phase == Phase.WAVE:
			_begin_level()
	elif phase == Phase.STREAM:
		_begin_break(break_seconds)
	if phase == Phase.BREAK:
		forecast_changed.emit(plan_for(wave + 1)) # The two modes count their enemies differently.


## Stream mode: starts a surge now (after its warning), or brings the next one closer.
func surge_now() -> void:
	if not _surge_warned:
		_surge_in = minf(_surge_in, surge_warning)


func _resume() -> void:
	if stream:
		_begin_level()
	else:
		_begin_break(break_seconds)


## Ends the build break now (the "next wave" key).
func skip_break() -> void:
	if phase == Phase.BREAK:
		if stream:
			_begin_level()
		else:
			_begin_wave()


## The nests on the map changed: later waves come from these (the forecast is made again).
func set_nests(list: Dictionary[int, float]) -> void:
	nests = list.duplicate()
	if phase != Phase.STOPPED or wave == 0:
		forecast_changed.emit(plan_for(wave + 1))


## Latest count of living enemies, from the world's per-tick stats.
func report_alive(count: int) -> void:
	_alive = count


## Counts [param count] enemies killed (surges grow with the run's kills).
func add_kills(count: int) -> void:
	kills += count


## How many times curve_count(wave) a surge announced now brings: a base, a part per wave,
## and a kill part that levels off at surge_kill_bonus; at most surge_size_max.
func surge_size() -> float:
	var killed: float = float(kills)
	var from_kills: float = surge_kill_bonus * killed / (killed + maxf(surge_kill_half, 1.0))
	return minf(surge_size_base + surge_size_per_wave * wave + from_kills, surge_size_max)


## Living enemies at the last report.
func alive() -> int:
	return _alive


## Enemies per second the flow brings at [param minute] of the run (stream mode).
func flow_at(minute: float) -> float:
	var last: int = mini(flow_minutes.size(), flow_per_second.size()) - 1
	if last < 0:
		return 0.0
	if minute >= flow_minutes[last]:
		return flow_per_second[last] * pow(flow_late_growth, minute - flow_minutes[last])
	if minute <= flow_minutes[0]:
		return flow_per_second[0]
	var i: int = 1
	while minute > flow_minutes[i]:
		i += 1
	var t: float = (minute - flow_minutes[i - 1]) / (flow_minutes[i] - flow_minutes[i - 1])
	var from: float = maxf(flow_per_second[i - 1], 0.001) # A factor can't grow out of 0.
	return from * pow(maxf(flow_per_second[i], 0.001) / from, t)


## How many enemies the flow brings while level [param number] lasts (1 = the first).
func flow_count(number: int) -> int:
	const STEPS: int = 20
	var total: float = 0.0
	for step: int in STEPS:
		total += flow_at((number - 1 + (step + 0.5) / STEPS) * stream_level_seconds / 60.0)
	return roundi(total * stream_level_seconds / STEPS)


## How many times flow_at comes in all: more with every front past the first (extra_front_share).
func flow_scale() -> float:
	return 1.0 + extra_front_share * maxi(nests.size() - 1, 0) if fronts else 1.0


## Minutes the flow has run. It follows the level clock, so a head start begins further along it.
func flow_minute() -> float:
	return (maxi(wave - 1, 0) * stream_level_seconds + elapsed) / 60.0


## How many enemies wave [param number] has on the wave curve (base_enemies and its growth). In
## stream mode the flow sets the numbers instead; surges and den hordes are still sized by this.
func curve_count(number: int) -> int:
	var count_scale: float = 1.0
	for step: int in range(1, number):
		count_scale *= growth_after(step, count_growth, late_count_growth, count_taper)
	return roundi(base_enemies * count_scale)


## What wave [param number] brings (1 = the first wave).
func plan_for(number: int) -> WavePlan:
	var hp_scale: float = 1.0
	for step: int in range(1, number):
		hp_scale *= growth_after(step, hp_growth, late_hp_growth, hp_taper)
	var total: int = roundi(flow_count(number) * flow_scale()) if stream else curve_count(number)
	var plan: WavePlan = WavePlan.new(number, _split(total, mix_for(number)), hp_scale)
	var variants: Array[EnemyVariant] = roll_variants(number, plan.counts)
	if stream:
		_fit_counts(variants, total)
	plan.set_variants(variants)
	if nests.is_empty():
		plan.sites = roll_sites(number)
	else:
		pick_nests(number, plan)
	return plan


## Which nests wave [param number] streams out of: 1 early on, later 1 to max_sites (never
## more than stand); of fronts, all of them. Sets [param plan]'s sites (their directions) and site_nests. Seeded like
## the variants, so the forecast matches the wave while the nests stay the same.
func pick_nests(number: int, plan: WavePlan) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash([run_seed, number, "nests"])
	var count: int = 1 if number < multi_site_from_wave else rng.randi_range(1, max_sites)
	if fronts:
		count = nests.size()
		plan.from_fronts = true
	var slots: Array[int] = nests.keys()
	slots.sort()
	for i: int in range(slots.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var swap: int = slots[i]
		slots[i] = slots[j]
		slots[j] = swap
	plan.sites = PackedFloat32Array()
	plan.site_nests = PackedInt32Array()
	for slot: int in slots.slice(0, mini(count, slots.size())):
		plan.sites.append(nests[slot])
		plan.site_nests.append(slot)


## Where wave [param number] comes from: 1 direction early on, later 1 to max_sites, at least
## site_spacing_degrees apart. Seeded by run_seed and the wave, like the variants.
func roll_sites(number: int) -> PackedFloat32Array:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash([run_seed, number, "sites"])
	var count: int = 1 if number < multi_site_from_wave else rng.randi_range(1, max_sites)
	var spacing: float = deg_to_rad(site_spacing_degrees)
	var sites: PackedFloat32Array = []
	var tries: int = 0
	while sites.size() < count and tries < 100:
		tries += 1
		var angle: float = rng.randf_range(-PI, PI)
		var apart: bool = true
		for other: float in sites:
			apart = apart and absf(angle_difference(angle, other)) >= spacing
		if apart:
			sites.append(angle)
	return sites


## Rolls wave [param number]'s variants from its plain [param counts] per kind: a kind with
## many enemies splits in two; each variant may roll an element, a bigger body and affixes
## (more likely in later waves). A tougher variant comes in fewer (count / HP multiplier).
## Seeded by run_seed and the wave, so the forecast matches what spawns.
func roll_variants(number: int, counts: Array[int]) -> Array[EnemyVariant]:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash([run_seed, number])
	var list: Array[EnemyVariant] = []
	for kind: int in counts.size():
		var groups: int = 2 if counts[kind] >= split_from_count else 1
		for group: int in groups:
			var share: int = counts[kind] / groups + (counts[kind] % groups if group == 0 else 0)
			if share <= 0:
				continue
			var variant: EnemyVariant = EnemyVariant.new(kind)
			variant.level = number
			if rng.randf() < _chance(number, element_from_wave, element_chance_per_wave, element_chance_max):
				variant.element = rng.randi_range(ElementCatalog.FIRE, ElementCatalog.count() - 1)
			var grow: float = _chance(number, grow_from_wave, grow_chance_per_wave, grow_chance_max)
			while variant.size < EnemyVariant.MAX_SIZE and rng.randf() < grow:
				variant.size += 1
			if rng.randf() < _chance(number, fast_from_wave, affix_chance_per_wave, affix_chance_max):
				variant.affixes |= EnemyVariant.FAST
			if rng.randf() < _chance(number, tough_from_wave, affix_chance_per_wave, affix_chance_max):
				variant.affixes |= EnemyVariant.TOUGH
			if kind != EnemyCatalog.FLYER and rng.randf() < _chance(number, sapper_from_wave, sapper_chance_per_wave,
					sapper_chance_max):
				variant.affixes |= EnemyVariant.SAPPER
			_keep_single_pixel(variant) # After every roll, so the dice (and forecasts) don't shift.
			variant.count = maxi(roundi(share / variant.hp_multiplier()), 1)
			list.append(variant)
	var boss: EnemyVariant = boss_for(number, rng)
	if boss != null:
		list.append(boss)
	return list


## Whether wave [param number] brings a boss (medium or big).
func is_boss_wave(number: int) -> bool:
	if boss_every <= 0 or number < boss_from_wave:
		return false
	return (number - boss_from_wave) % boss_every == 0 or is_big_boss_wave(number)


## Whether wave [param number]'s boss is a big one.
func is_big_boss_wave(number: int) -> bool:
	return big_boss_every > 0 and number >= boss_from_wave and number % big_boss_every == 0


## The expected base's whole turret damage per second at wave [param number] (power_waves /
## power_dps: even growth between the points, the last stretch's growth past the end).
func expected_dps(number: int) -> float:
	var last: int = mini(power_waves.size(), power_dps.size()) - 1
	if last < 0:
		return 0.0
	if last == 0 or number <= power_waves[0]:
		return power_dps[0]
	var i: int = 1
	while i < last and number > power_waves[i]:
		i += 1
	var t: float = float(number - power_waves[i - 1]) / (power_waves[i] - power_waves[i - 1])
	return power_dps[i - 1] * pow(power_dps[i] / power_dps[i - 1], t)


## Wave [param number]'s boss, or null when it has none: a medium boss every boss_every waves
## from boss_from_wave, a big one every big_boss_every waves instead (is_big_boss_wave). Its HP
## is seconds of expected_dps, not the wave's HP scale; it may roll an element like the rest.
func boss_for(number: int, rng: RandomNumberGenerator) -> EnemyVariant:
	if not is_boss_wave(number):
		return null
	var boss: EnemyVariant = EnemyVariant.new(EnemyCatalog.MULTIPIXEL, 1)
	boss.level = number
	boss.affixes = EnemyVariant.BOSS
	boss.big = is_big_boss_wave(number)
	if boss.big:
		boss.size = big_boss_size + big_boss_growth * (floori(float(number) / big_boss_every) - 1)
		boss.fixed_hp = big_boss_seconds * expected_dps(number)
		boss.fixed_speed = big_boss_speed
		boss.essence = big_boss_essence
	else:
		var since: int = number - boss_from_wave
		boss.size = boss_size + boss_growth * floori(since / 10.0)
		boss.fixed_hp = boss_seconds * expected_dps(number)
		boss.fixed_speed = boss_speed
		boss.essence = boss_essence + boss_essence_growth * floori(float(since) / boss_every)
	if rng.randf() < _chance(number, element_from_wave, element_chance_per_wave, element_chance_max):
		boss.element = rng.randi_range(ElementCatalog.FIRE, ElementCatalog.count() - 1)
	return boss


## A copy of [param variant] with only what wave [param number] allows (user, 2026-12-17: dens
## follow the waves): a digger or flyer before its wave comes as a plain swarm or multipixel, and
## elements, bigger bodies and affixes not yet in play are dropped. The Boss flag stays.
func allowed_variant(variant: EnemyVariant, number: int) -> EnemyVariant:
	var kind: int = variant.kind
	if kind == EnemyCatalog.DIGGER and number < digger_from_wave:
		kind = EnemyCatalog.SWARM
	elif kind == EnemyCatalog.FLYER and number < flyer_from_wave:
		kind = EnemyCatalog.MULTIPIXEL
	if kind == EnemyCatalog.MULTIPIXEL and not multipixels and not variant.has(EnemyVariant.BOSS):
		kind = EnemyCatalog.SWARM
	var copy: EnemyVariant = EnemyVariant.new(kind, variant.count)
	copy.level = variant.level
	copy.still = variant.still
	copy.essence = variant.essence
	copy.from_den = variant.from_den
	copy.big = variant.big
	copy.fixed_hp = variant.fixed_hp
	copy.fixed_speed = variant.fixed_speed
	if number >= grow_from_wave: # The pixels it grew, on top of its (maybe new) kind's body.
		var grown: int = variant.size - EnemyVariant.new(variant.kind).size
		copy.size = mini(copy.size + grown, maxi(EnemyVariant.MAX_SIZE, copy.size))
	if number >= element_from_wave:
		copy.element = variant.element
	var affixes: int = variant.affixes
	if number < fast_from_wave:
		affixes &= ~EnemyVariant.FAST
	if number < tough_from_wave:
		affixes &= ~EnemyVariant.TOUGH
	if number < sapper_from_wave:
		affixes &= ~EnemyVariant.SAPPER
	copy.affixes = affixes
	_keep_single_pixel(copy)
	return copy


# With multipixels off (user, 2026-12-22: the horde is single pixels, anything bigger is for
# bosses and rare spawns), a non-boss [param variant] keeps its kind's body, and a digger or
# flyer drops its element and affixes so it comes as a 1 px horde stack (GpuWorld.routes_to_horde),
# not a 2-3 px agent.
func _keep_single_pixel(variant: EnemyVariant) -> void:
	if multipixels or variant.has(EnemyVariant.BOSS):
		return
	variant.size = EnemyVariant.new(variant.kind).size
	if variant.kind == EnemyCatalog.DIGGER or variant.kind == EnemyCatalog.FLYER:
		variant.element = ElementCatalog.NONE
		variant.affixes = 0


# Scales [param variants] (bosses left out) so they add up to [param total]: tougher ones come in
# fewer, but the flow's numbers don't dip in a level that rolled some.
func _fit_counts(variants: Array[EnemyVariant], total: int) -> void:
	var sum: int = 0
	for variant: EnemyVariant in variants:
		sum += 0 if variant.has(EnemyVariant.BOSS) else variant.count
	if sum <= 0:
		return
	var shares: Array[float] = []
	for variant: EnemyVariant in variants:
		shares.append(0.0 if variant.has(EnemyVariant.BOSS) else float(variant.count) / sum)
	var fitted: Array[int] = _split(total, shares)
	for i: int in variants.size():
		if not variants[i].has(EnemyVariant.BOSS):
			variants[i].count = fitted[i]


# A chance that starts at [param from_wave] and grows by [param per_wave] up to [param most].
static func _chance(number: int, from_wave: int, per_wave: float, most: float) -> float:
	return clampf(per_wave * (number - from_wave + 1), 0.0, most)


## How much [param number] grows into the next: [param early] before the taper starts, then
## easing toward [param late] by [param taper] per wave.
func growth_after(number: int, early: float, late: float, taper: float) -> float:
	if number < taper_from_wave:
		return early
	return late + (early - late) * pow(taper, number - taper_from_wave + 1)


## Share of each EnemyCatalog kind in wave [param number] (sums to 1): later waves bring
## more multipixels, then diggers, then flyers.
func mix_for(number: int) -> Array[float]:
	var w: float = float(number)
	var multipixel: float = 0.25 + minf(0.15, 0.02 * w) if multipixels else 0.0
	var digger: float = minf(0.2, 0.04 * (w - digger_from_wave + 1)) if number >= digger_from_wave else 0.0
	var flyer: float = minf(0.15, 0.03 * (w - flyer_from_wave + 1)) if number >= flyer_from_wave else 0.0
	var mix: Array[float] = [1.0 - multipixel - digger - flyer, multipixel, digger, flyer]
	return mix


func _physics_process(delta: float) -> void:
	var cost_start: int = Time.get_ticks_usec()
	match phase:
		Phase.BREAK:
			_break_left -= delta
			if _break_left <= 0.0:
				if stream:
					_begin_level()
				else:
					_begin_wave()
		Phase.STREAM:
			_stream_tick(delta)
		Phase.WAVE:
			elapsed += delta
			if not _queue.is_empty():
				_spawn_carry += _spawn_rate * delta
				var count: int = mini(int(_spawn_carry), _queue.size())
				if count > 0:
					_spawn_carry -= count
					_empty_time = 0.0
					var counts: Array[int] = []
					counts.resize(current_plan.variants.size())
					counts.fill(0)
					for i: int in count:
						counts[_queue.pop_back()] += 1
					spawn_requested.emit(counts)
			else:
				_since_spawned += delta
				_empty_time = _empty_time + delta if _alive == 0 else 0.0
				if _empty_time >= clear_delay or _since_spawned >= timeout_for(current_plan):
					_begin_break(break_seconds)
			_announce_remaining()
	FrameCosts.add(&"waves", cost_start)


## How long after its last spawn [param plan]'s wave may run before the next break starts:
## wave_timeout plus timeout_per_enemy for each of its enemies, capped at wave_timeout_max.
func timeout_for(plan: WavePlan) -> float:
	var count: int = plan.total_count() if plan != null else 0
	return minf(wave_timeout + timeout_per_enemy * count, maxf(wave_timeout_max, wave_timeout))


func _begin_break(seconds: float) -> void:
	phase = Phase.BREAK
	_break_left = seconds
	break_started.emit(seconds)


func _begin_wave() -> void:
	wave += 1
	phase = Phase.WAVE
	current_plan = plan_for(wave)
	_queue.clear()
	for index: int in current_plan.variants.size():
		for i: int in current_plan.variants[index].count:
			_queue.append(index)
	# Fisher-Yates with our own generator, so kinds arrive mixed (Array.shuffle uses the global one).
	for i: int in range(_queue.size() - 1, 0, -1):
		var j: int = _rng.randi_range(0, i)
		var swap: int = _queue[i]
		_queue[i] = _queue[j]
		_queue[j] = swap
	_spawn_rate = _queue.size() / spawn_seconds
	_spawn_carry = 0.0
	_empty_time = 0.0
	_since_spawned = 0.0
	elapsed = 0.0
	_alive = 0
	wave_started.emit(current_plan)
	forecast_changed.emit(plan_for(wave + 1))


## Stream mode: the next level starts now (its plan loaded like a wave's, its boss spawned).
func _begin_level() -> void:
	var first: bool = phase != Phase.STREAM
	wave += 1
	phase = Phase.STREAM
	current_plan = plan_for(wave)
	_level_left = stream_level_seconds
	_weights = PackedInt32Array()
	var total: int = 0
	for variant: EnemyVariant in current_plan.variants:
		if not variant.affixes & EnemyVariant.BOSS:
			total += variant.count
		_weights.append(total)
	if first:
		_stream_carry = 0.0
		_surge_left = 0.0
		_rest_left = 0.0
		_schedule_surge()
	wave_started.emit(current_plan) # Listeners close the last level's record with its elapsed time.
	elapsed = 0.0
	forecast_changed.emit(plan_for(wave + 1))
	if _sealed():
		sealed_levels += 1 # Its boss comes with the pent-up surge, if this level is still on then.
		return
	_spawn_bosses()
	if not first and _surge_left <= 0.0 and _rng.randf() < rest_chance:
		_rest_left = rest_seconds
		rest_started.emit(rest_seconds)


## The current level's bosses, if it has any.
func _spawn_bosses() -> void:
	var bosses: Array[int] = []
	bosses.resize(current_plan.variants.size())
	bosses.fill(0)
	var any_boss: bool = false
	for index: int in current_plan.variants.size():
		if current_plan.variants[index].affixes & EnemyVariant.BOSS:
			bosses[index] = current_plan.variants[index].count
			any_boss = true
	if any_boss:
		if current_plan.site_nests.is_empty() and not nests.is_empty():
			var from: int = surge_nest() # The level began before any nest was open.
			stream_site_chosen.emit(nests[from], from)
		spawn_requested.emit(bosses)


## Stream mode with nothing to send enemies from (see sources_only).
func _sealed() -> bool:
	return sources_only and nests.is_empty()


## The first pocket opened after levels passed sealed: what built up pours out as a surge now,
## from the most stirred open nest, with the level's boss.
func _pour_out() -> void:
	sealed_levels = 0
	_rest_left = 0.0
	_surge_nest = surge_nest()
	_surge_warned = true
	_surge_scale = surge_size()
	surge_warned.emit(0.0, _surge_count(), nests[_surge_nest])
	_surge_left = surge_seconds
	surge_started.emit(_surge_count())
	_schedule_surge()
	_spawn_bosses()


## Stream mode: whether the surge clock waits (user, 2026-12-22: no surges on a boss wave). It
## waits through a boss level, and near the end of the level before one, so a surge (its warning
## and its run) never reaches into a boss level, and for as long as a wave boss is alive
## (boss_alive, 2026-12-23: a slow boss is still walking when its level ends), at most
## boss_hold_seconds past its level. A surge already announced still comes.
func surge_held() -> bool:
	if is_boss_wave(wave) or (boss_alive and _boss_held_for < boss_hold_seconds):
		return true
	return is_boss_wave(wave + 1) and _level_left < surge_warning + surge_seconds


func _schedule_surge() -> void:
	_surge_in = _rng.randf_range(surge_gap_min, maxf(surge_gap_max, surge_gap_min))
	_surge_warned = false


## How many enemies a level's plan brings, bosses left out.
func _level_count() -> int:
	return _weights[-1] if not _weights.is_empty() else 0


# How many enemies the announced or running surge brings.
func _surge_count() -> int:
	return roundi(curve_count(wave) * _surge_scale)


## Stream mode: the nests' shares of the stream (see nest_rates).
func set_nest_rates(rates: Dictionary[int, float]) -> void:
	nest_rates = rates.duplicate()


## A nest's share of the stream (1 when unknown).
func rate_of_nest(slot: int) -> float:
	return nest_rates.get(slot, 1.0)


## How much faster the surge clock runs: as fast as the most stirred nest streams, never slower
## than normal (user, 2026-12-17: a stirred-up nest brings the next surge early).
func surge_clock() -> float:
	var fastest: float = 1.0
	for slot: int in nests:
		fastest = maxf(fastest, rate_of_nest(slot))
	return fastest


## Where the next surge comes from: the most stirred nest (the first of a tie by slot), -1
## without nests.
func surge_nest() -> int:
	var best: int = -1
	var slots: Array[int] = nests.keys()
	slots.sort()
	for slot: int in slots:
		if best < 0 or rate_of_nest(slot) > rate_of_nest(best):
			best = slot
	return best


## Stream mode: enemies per second from each nest this moment ([param stream_rate] split by the
## nests' rates, their mean scaling it, so all nests quiet = quiet_rate x; plus
## [param surge_rate] from the surge's nest). Empty without nests.
func nest_spawn_rates(stream_rate: float, surge_rate: float) -> Dictionary[int, float]:
	var result: Dictionary[int, float] = {}
	if nests.is_empty():
		return result
	for slot: int in nests:
		result[slot] = stream_rate * rate_of_nest(slot) / nests.size()
	if surge_rate > 0.0:
		var to: int = _surge_nest if nests.has(_surge_nest) else surge_nest()
		result[to] += surge_rate
	return result


func _stream_tick(delta: float) -> void:
	elapsed += delta
	_level_left -= delta
	if _level_left <= 0.0:
		_begin_level()
	if _sealed():
		_announce_remaining()
		return
	if sealed_levels > 1:
		_pour_out()
	elif sealed_levels == 1: # Opened in the level it went sealed into: nothing built up yet.
		sealed_levels = 0
		_spawn_bosses()
	var stream_rate: float = 0.0
	var surge_rate: float = 0.0
	if _rest_left > 0.0:
		_rest_left -= delta
	else:
		stream_rate = flow_at(flow_minute()) * flow_scale()
		_surge_in -= delta * surge_clock()
		_boss_held_for = _boss_held_for + delta if boss_alive and not is_boss_wave(wave) else 0.0
		if not _surge_warned and surge_held():
			_surge_in = maxf(_surge_in, surge_warning * surge_clock() + 0.01) # Waits just short of its warning.
		if not _surge_warned and _surge_in <= surge_warning * surge_clock():
			_surge_warned = true
			_surge_nest = surge_nest()
			var angle: float = nests[_surge_nest] if _surge_nest >= 0 else NAN
			_surge_scale = surge_size()
			surge_warned.emit(maxf(_surge_in, 0.0) / surge_clock(), _surge_count(), angle)
		if _surge_in <= 0.0:
			_surge_left = surge_seconds
			surge_started.emit(_surge_count())
			_schedule_surge()
	if _surge_left > 0.0:
		_surge_left -= delta
		surge_rate = _surge_count() / maxf(surge_seconds, 1.0)
	var per_nest: Dictionary[int, float] = nest_spawn_rates(stream_rate, surge_rate)
	var rate: float = stream_rate + surge_rate
	if not per_nest.is_empty():
		rate = 0.0
		for slot: int in per_nest:
			rate += per_nest[slot]
	_stream_carry += rate * delta
	var count: int = int(_stream_carry)
	if count > 0 and _level_count() > 0:
		_stream_carry -= count
		# One nest per batch, picked by its share: the GPU spawns a tick's batch round the sites
		# set for it, and over time each nest gets its share.
		if not per_nest.is_empty():
			var pick: float = _rng.randf() * rate
			var chosen: int = -1
			for slot: int in per_nest:
				chosen = slot
				pick -= per_nest[slot]
				if pick < 0.0:
					break
			stream_site_chosen.emit(nests[chosen], chosen)
		var counts: Array[int] = []
		counts.resize(current_plan.variants.size())
		counts.fill(0)
		for i: int in count:
			var pick: int = _rng.randi_range(0, _level_count() - 1)
			var index: int = 0
			while _weights[index] <= pick:
				index += 1
			counts[index] += 1
		spawn_requested.emit(counts)
	_announce_remaining()


func _announce_remaining() -> void:
	var remaining: int = _queue.size() + _alive
	if remaining != _last_remaining:
		_last_remaining = remaining
		enemies_remaining_changed.emit(remaining)


# Splits [param total] by [param shares] into whole counts that add up to it exactly
# (largest remainder first).
static func _split(total: int, shares: Array[float]) -> Array[int]:
	var counts: Array[int] = []
	var remainders: Array[float] = []
	var given: int = 0
	for share: float in shares:
		var exact: float = total * share
		counts.append(floori(exact))
		remainders.append(exact - floori(exact))
		given += floori(exact)
	while given < total:
		var best: int = 0
		for kind: int in remainders.size():
			if remainders[kind] > remainders[best]:
				best = kind
		counts[best] += 1
		remainders[best] = -1.0
		given += 1
	return counts
