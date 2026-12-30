# WaveDirector

`game/wave_director.gd` · extends `Node`

Runs the wave loop: a build break, then a wave that spawns over a few seconds, and the next break once every enemy of the wave is gone. Each wave follows a WavePlan made ahead of time (`plan_for()`), so the coming wave can be shown as a forecast.

Difficulty: enemy count and HP both grow by a factor per wave (easing after taper_from_wave). Each kind's enemies come as rolled variants (size, element, affixes; see `roll_variants()`); tougher variants come in fewer, so a wave's total HP stays on the curve.

Stream mode (the surface and cave worlds) has no breaks: enemies come as one continuous flow that builds up over the run (DESIGN.md "Enemy flow"; see `flow_at()`). The level still sets how tough they are, which kinds come and the bosses, but not how many.

## Signals

- `break_started(seconds: float)`
- `wave_started(plan: WavePlan)`
- `forecast_changed(plan: WavePlan)`: The next wave's plan is known (sent when a run starts and whenever a wave starts).
- `spawn_requested(counts: Array[int])`: Ask the world to spawn more enemies now: how many of each of the current plan's variants.
- `enemies_remaining_changed(remaining: int)`
- `surge_warned(seconds: float, count: int, angle: float)`: Stream mode: a surge of about *count* enemies starts in *seconds*, from *angle* (a direction from the core; NAN when there are no nests).
- `stream_site_chosen(angle: float, nest: int)`: Stream mode with nests: the spawns that follow come out of nest *nest* (at direction *angle*). Sent before each spawn_requested.
- `surge_started(count: int)`: Stream mode: a surge started, *count* enemies over surge_seconds.
- `rest_started(seconds: float)`: Stream mode: a rest started: no enemies for *seconds*.

## Properties

- `@export first_break_seconds: float = 20.0`
- `@export break_seconds: float = 12.0`
- `@export spawn_seconds: float = 8.0`
- `@export base_enemies: int = 20`: Enemies in wave 1.
- `@export count_growth: float = 1.25`: Each wave brings this many times the enemies of the one before (until the taper starts).
- `@export hp_growth: float = 1.15`: Each wave's enemies have this many times the HP of the one before (until the taper starts).
- `@export taper_from_wave: int = 8`: From this wave on, the growth per wave eases toward the late values below, so long runs stay possible: the gap left shrinks by the taper factor every wave.
- `@export late_count_growth: float = 1.06`: Growth per wave the taper eases toward: mostly more enemies, barely tougher ones.
- `@export late_hp_growth: float = 1.02`
- `@export_range(0.0, 1.0) count_taper: float = 0.9`: Share of the extra growth kept each wave after the taper starts (lower = eases faster).
- `@export_range(0.0, 1.0) hp_taper: float = 0.75`
- `@export digger_from_wave: int = 11`: First wave with diggers / flyers in the mix. Waves 1-10 bring only standard enemies (plain smalls and multipixels; user, 2026-12-17: time to get ready before anything crazy), so every special kind and roll below starts at 11 or later, still one at a time.
- `@export flyer_from_wave: int = 13`
- `@export multipixels: bool = false`: Off: nothing bigger than 1 px in waves or den hordes but bosses (user, 2026-12-22: the horde is single pixels, multipixels are for bosses and rare spawns): no Multipixel kind (its share goes to the swarm), no grown bodies, and diggers and flyers come plain (horde stacks).
- `@export split_from_count: int = 16`: A kind with at least this many enemies in a wave splits into two variants.
- `@export element_from_wave: int = 12`: From this wave on, a variant may roll an element; the chance grows per wave up to the max.
- `@export element_chance_per_wave: float = 0.1`
- `@export element_chance_max: float = 0.6`
- `@export grow_from_wave: int = 13`: From this wave on, a variant may grow a pixel (and again with the same chance).
- `@export grow_chance_per_wave: float = 0.08`
- `@export grow_chance_max: float = 0.5`
- `@export fast_from_wave: int = 14`: From these waves on, a variant may roll Fast / Tough.
- `@export tough_from_wave: int = 15`
- `@export affix_chance_per_wave: float = 0.05`
- `@export affix_chance_max: float = 0.3`
- `@export sapper_from_wave: int = 16`: Sapper (ground kinds only): from this wave, chance per wave and most.
- `@export sapper_chance_per_wave: float = 0.04`
- `@export sapper_chance_max: float = 0.3`
- `@export boss_from_wave: int = 10`: Boss ladder (user, 2026-12-22): a medium boss every boss_every waves from boss_from_wave, and a big boss every big_boss_every waves in place of that wave's medium one. 0 = none.
- `@export boss_every: int = 5`
- `@export big_boss_every: int = 25`
- `@export boss_seconds: float = 3.0`: Bosses test the player's power (user, 2026-12-22: a fixed curve, not the player's measured DPS): a boss's HP is this many seconds of the expected base's whole turret damage per second at its wave (expected_dps). Only part of a base reaches a boss's path, so it lives far longer.
- `@export big_boss_seconds: float = 10.0`
- `@export power_waves: PackedInt32Array = [1, 10, 25, 50]`: The expected base's total turret DPS on a first run (no tech points) at the waves in power_waves, growing evenly (exponentially) in between and past the last at the last stretch's rate. Claude's first guess (2026-12-22): ~35 turrets at W10, ~150 at W25 and ~400 at W50 at 4 DPS each, upgrades ×1.3 / ×2.5 / ×4.
- `@export power_dps: PackedFloat32Array = [8.0, 180.0, 1500.0, 6400.0]`
- `@export boss_size: int = 7`: Body size: a medium boss starts at boss_size px and grows boss_growth px every 10 waves; a big boss at big_boss_size, big_boss_growth px more each. Size sets speed and crush, not HP.
- `@export boss_growth: int = 1`
- `@export big_boss_size: int = 13`
- `@export big_boss_growth: int = 2`
- `@export boss_speed: float = 4.0`: Pixels per second (user, 2026-12-22: slow bosses down, so the turrets along their path get longer at them; a 7 px boss walked ~10.5 px/s by its size). Size no longer sets their speed.
- `@export big_boss_speed: float = 3.0`
- `@export boss_hold_seconds: float = 60.0`: Stream mode: how long past its boss level a living wave boss still holds the surge clock (user, 2026-12-23: a stuck boss held surges for good).
- `@export boss_essence: int = 5`: Essence a wave boss spills as shards when it dies (user, 2026-12-22: bosses give essence; Core repair's first level costs 5): a medium boss boss_essence plus boss_essence_growth for each medium boss before it, a big boss big_boss_essence.
- `@export boss_essence_growth: int = 1`
- `@export big_boss_essence: int = 20`
- `@export multi_site_from_wave: int = 4`: A wave comes from 1 site until this wave, then from 1 to max_sites.
- `@export_range(1, 3) max_sites: int = 3`
- `@export site_spacing_degrees: float = 60.0`: Least angle between two sites of one wave.
- `@export clear_delay: float = 0.5`: A wave counts as cleared only after no enemy has been alive for this long (the GPU counters arrive a frame or two late).
- `@export wave_timeout: float = 45.0`: Once everything has spawned, the next break starts after this long even if stragglers are still alive (they keep coming)...
- `@export timeout_per_enemy: float = 0.06`: ...plus this much per enemy in the wave, up to wave_timeout_max (user, 2026-12-15: bigger waves need more time to be beaten before the next one comes; see timeout_for).
- `@export wave_timeout_max: float = 120.0`
- `@export stream_break_seconds: float = 5.0`: The first break in stream mode: short, so the trickle starts almost at once (user, 2026-12-30).
- `@export flow_minutes: PackedFloat32Array = [0.0, 10.0, 20.0, 30.0]`: The flow (user, 2026-12-30; DESIGN.md "Enemy flow"): how many enemies come per second at each of these minutes of the run, growing evenly (by a factor) in between. In all about 2.7k by minute 10, 13k by 20 and 51k by 30. It starts as strong as level 7 first was (user, after playing). Minutes go up; both lists are the same length.
- `@export flow_per_second: PackedFloat32Array = [2.8, 7.0, 33.0, 110.0]`
- `@export flow_late_growth: float = 1.06`: Past the last point the flow grows by this factor every minute.
- `@export extra_front_share: float = 0.5`: Every front past the first brings this share of the flow on top (user, 2026-12-30: a front adds enemies, it doesn't split them).
- `@export stream_level_seconds: float = 60.0`: The level (the wave number in stream mode) rises by one every this many seconds.
- `@export surge_gap_min: float = 150.0`: Seconds between surges (picked at random in this range).
- `@export surge_gap_max: float = 270.0`
- `@export surge_size_base: float = 0.5`: A surge brings surge_size() times curve_count(wave) enemies on top of the stream. The wave counts and the run's kills add a part that levels off (user, 2026-12-23: a strong base isn't punished without end for its kills): surge_size_base + surge_size_per_wave × wave + surge_kill_bonus × kills / (kills + surge_kill_half), at most surge_size_max (user, 5x). About 1.2x at W9, 1.7x at W13, 2.3x at W17 (~1,600 kills), 3.2x at W22 (~7,000 kills)...
- `@export surge_size_per_wave: float = 0.05`
- `@export surge_kill_bonus: float = 2.0`: The most the kills can add, and the kills at which they add half of it.
- `@export surge_kill_half: float = 2000.0`
- `@export surge_size_max: float = 5.0`
- `@export surge_seconds: float = 20.0`: ...over this many seconds, announced this long before.
- `@export surge_warning: float = 20.0`
- `@export_range(0.0, 1.0) rest_chance: float = 0.0`: Chance per level that a rest follows: no enemies for rest_seconds. Off since the flow is continuous (user, 2026-12-30).
- `@export rest_seconds: float = 40.0`
- `static keep_stream: bool = false`: Stream mode is kept across restarts (a static survives the scene reload).
- `sources_only: bool = false`: Stream mode: enemies only come out of nests (set_nests: the ones with a path to the core). In the closed underground world nothing else is out there, so while every nest is sealed no enemies come and the surge clock waits, but the level still rises (user, 2026-12-17: time presses from the start). Opening a pocket after levels have passed while sealed starts a surge from it at once (only if a whole level passed sealed): the nests built up behind the rock.
- `sealed_levels: int = 0`: Stream mode: levels began while every nest was sealed and nothing has poured out yet.
- `fronts: bool = false`: The nests are fronts on the map's edge (FrontDirector, the surface world): every one of them sends enemies all the time, and each adds to the flow (flow_scale).
- `wave: int = 0`
- `phase: Phase = Phase.BREAK`
- `sandbox: bool = false`: Debug sandbox mode (see set_sandbox).
- `current_plan: WavePlan = null`: The wave being fought (or the last one), null before wave 1.
- `elapsed: float = 0.0`: Seconds since the current wave started.
- `run_seed: int = 0`: Seeds every wave's variant rolls, so a plan is the same each time it is made.
- `nests: Dictionary[int, float] = {}`: The nests on the map (slot -> direction from the core; see NestDirector): waves come from them while any stand.
- `stream: bool = false`: Stream mode on (see set_stream).
- `boss_alive: bool = false`: A wave boss is alive in the world (the owner sets it from GpuWorld.wave_boss_alive): the surge clock waits (surge_held), for at most boss_hold_seconds after its boss level.
- `kills: int = 0`: Enemies killed this run (the owner adds them, add_kills): surges grow with them.
- `nest_rates: Dictionary[int, float] = {}`: Stream mode: each nest's share of the stream (slot -> multiplier, NestDirector.rates: noise stirs nests up); nests missing here stream at 1x. The surge comes from _surge_nest.

## Enums

- `Phase { BREAK, WAVE, STOPPED, STREAM }`: STREAM: no breaks; enemies come all the time (flow_at), the level rising every stream_level_seconds, with surges on top.

## Methods

- `start(fixed_seed: int = -1, skipped: int = 0, streams: bool = false) -> void`: Starts the run: the first break, then waves. *fixed_seed* fixes every roll of the run (waves, nests, dens); negative picks a random one. *skipped* waves count as over (the tech tree's Head start): the first break is as much longer as their breaks were, to spend what they gave. *streams*: the map runs in stream mode (else only if it was kept on, keep_stream).
- `stop() -> void`
- `set_sandbox(on: bool) -> void`: Debug sandbox: no automatic waves while on (spawns come from the spawn controller). Off again, the next wave's break starts (or the stream goes on).
- `set_stream(on: bool) -> void`: Stream mode: no breaks; enemies stream in all the time, the level rising every stream_level_seconds, surges on top. Kept across restarts. Off again, the next break starts. The first break of a run still happens (time to build).
- `surge_now() -> void`: Stream mode: starts a surge now (after its warning), or brings the next one closer.
- `skip_break() -> void`: Ends the build break now (the "next wave" key).
- `set_nests(list: Dictionary[int, float]) -> void`: The nests on the map changed: later waves come from these (the forecast is made again).
- `report_alive(count: int) -> void`: Latest count of living enemies, from the world's per-tick stats.
- `add_kills(count: int) -> void`: Counts *count* enemies killed (surges grow with the run's kills).
- `surge_size() -> float`: How many times curve_count(wave) a surge announced now brings: a base, a part per wave, and a kill part that levels off at surge_kill_bonus; at most surge_size_max.
- `alive() -> int`: Living enemies at the last report.
- `flow_at(minute: float) -> float`: Enemies per second the flow brings at *minute* of the run (stream mode).
- `flow_count(number: int) -> int`: How many enemies the flow brings while level *number* lasts (1 = the first).
- `flow_scale() -> float`: How many times flow_at comes in all: more with every front past the first (extra_front_share).
- `flow_minute() -> float`: Minutes the flow has run. It follows the level clock, so a head start begins further along it.
- `curve_count(number: int) -> int`: How many enemies wave *number* has on the wave curve (base_enemies and its growth). In stream mode the flow sets the numbers instead; surges and den hordes are still sized by this.
- `plan_for(number: int) -> WavePlan`: What wave *number* brings (1 = the first wave).
- `pick_nests(number: int, plan: WavePlan) -> void`: Which nests wave *number* streams out of: 1 early on, later 1 to max_sites (never more than stand); of fronts, all of them. Sets *plan*'s sites (their directions) and site_nests. Seeded like the variants, so the forecast matches the wave while the nests stay the same.
- `roll_sites(number: int) -> PackedFloat32Array`: Where wave *number* comes from: 1 direction early on, later 1 to max_sites, at least site_spacing_degrees apart. Seeded by run_seed and the wave, like the variants.
- `roll_variants(number: int, counts: Array[int]) -> Array[EnemyVariant]`: Rolls wave *number*'s variants from its plain *counts* per kind: a kind with many enemies splits in two; each variant may roll an element, a bigger body and affixes (more likely in later waves). A tougher variant comes in fewer (count / HP multiplier). Seeded by run_seed and the wave, so the forecast matches what spawns.
- `is_boss_wave(number: int) -> bool`: Whether wave *number* brings a boss (medium or big).
- `is_big_boss_wave(number: int) -> bool`: Whether wave *number*'s boss is a big one.
- `expected_dps(number: int) -> float`: The expected base's whole turret damage per second at wave *number* (power_waves / power_dps: even growth between the points, the last stretch's growth past the end).
- `boss_for(number: int, rng: RandomNumberGenerator) -> EnemyVariant`: Wave *number*'s boss, or null when it has none: a medium boss every boss_every waves from boss_from_wave, a big one every big_boss_every waves instead (is_big_boss_wave). Its HP is seconds of expected_dps, not the wave's HP scale; it may roll an element like the rest.
- `allowed_variant(variant: EnemyVariant, number: int) -> EnemyVariant`: A copy of *variant* with only what wave *number* allows (user, 2026-12-17: dens follow the waves): a digger or flyer before its wave comes as a plain swarm or multipixel, and elements, bigger bodies and affixes not yet in play are dropped. The Boss flag stays.
- `growth_after(number: int, early: float, late: float, taper: float) -> float`: How much *number* grows into the next: *early* before the taper starts, then easing toward *late* by *taper* per wave.
- `mix_for(number: int) -> Array[float]`: Share of each EnemyCatalog kind in wave *number* (sums to 1): later waves bring more multipixels, then diggers, then flyers.
- `timeout_for(plan: WavePlan) -> float`: How long after its last spawn *plan*'s wave may run before the next break starts: wave_timeout plus timeout_per_enemy for each of its enemies, capped at wave_timeout_max.
- `surge_held() -> bool`: Stream mode: whether the surge clock waits (user, 2026-12-22: no surges on a boss wave). It waits through a boss level, and near the end of the level before one, so a surge (its warning and its run) never reaches into a boss level, and for as long as a wave boss is alive (boss_alive, 2026-12-23: a slow boss is still walking when its level ends), at most boss_hold_seconds past its level. A surge already announced still comes.
- `set_nest_rates(rates: Dictionary[int, float]) -> void`: Stream mode: the nests' shares of the stream (see nest_rates).
- `rate_of_nest(slot: int) -> float`: A nest's share of the stream (1 when unknown).
- `surge_clock() -> float`: How much faster the surge clock runs: as fast as the most stirred nest streams, never slower than normal (user, 2026-12-17: a stirred-up nest brings the next surge early).
- `surge_nest() -> int`: Where the next surge comes from: the most stirred nest (the first of a tie by slot), -1 without nests.
- `nest_spawn_rates(stream_rate: float, surge_rate: float) -> Dictionary[int, float]`: Stream mode: enemies per second from each nest this moment (*stream_rate* split by the nests' rates, their mean scaling it, so all nests quiet = quiet_rate x; plus *surge_rate* from the surge's nest). Empty without nests.

## Private methods

`_resume`, `_keep_single_pixel`, `_fit_counts`, `_chance`, `_physics_process`, `_begin_break`, `_begin_wave`, `_begin_level`, `_spawn_bosses`, `_sealed`, `_pour_out`, `_schedule_surge`, `_level_count`, `_surge_count`, `_stream_tick`, `_announce_remaining`, `_split`

## In scenes and resources

- `game/main.tscn` node `WaveDirector` (Node)

## Uses

[ElementCatalog](ElementCatalog.md), [EnemyCatalog](EnemyCatalog.md), [EnemyVariant](EnemyVariant.md), [FrameCosts](FrameCosts.md), [WavePlan](WavePlan.md)

## Used by

[DenDirector](DenDirector.md), [Main](Main.md)

## Tested by

[ScenarioTest](ScenarioTest.md), [test_dens](test_dens.md), [test_fronts](test_fronts.md), [test_nests](test_nests.md), [test_noise](test_noise.md), [test_progression_sim](test_progression_sim.md), [test_sandbox_tools](test_sandbox_tools.md), [test_sappers_bosses](test_sappers_bosses.md), [test_tech_tree](test_tech_tree.md), [test_waves](test_waves.md)
