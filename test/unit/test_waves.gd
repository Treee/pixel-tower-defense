extends GutTest
## WaveDirector's plans (the forecast), WavePlan totals and the per-wave WaveLog.

var director: WaveDirector


func before_each() -> void:
	director = autofree(WaveDirector.new())


func test_plain_counts_add_up_to_the_curve() -> void:
	for wave: int in [1, 2, 5, 10, 20]:
		var scale: float = 1.0
		for w: int in range(1, wave):
			scale *= director.growth_after(w, director.count_growth, director.late_count_growth, director.count_taper)
		var plain: WavePlan = WavePlan.new(wave, WaveDirector._split(roundi(director.base_enemies * scale),
			director.mix_for(wave)), 1.0)
		assert_eq(plain.total_count(), roundi(director.base_enemies * scale), "wave %d" % wave)
		assert_eq(director.plan_for(wave).counts.size(), EnemyCatalog.count())


# Wave [param wave]'s plan before variants are rolled (the curve itself).
func _plain(wave: int) -> WavePlan:
	var plan: WavePlan = director.plan_for(wave)
	var total: int = 0
	var scale: float = 1.0
	for w: int in range(1, wave):
		scale *= director.growth_after(w, director.count_growth, director.late_count_growth, director.count_taper)
	total = roundi(director.base_enemies * scale)
	return WavePlan.new(wave, WaveDirector._split(total, director.mix_for(wave)), plan.hp_scale)


func test_first_wave_is_base_strength() -> void:
	var plan: WavePlan = director.plan_for(1)
	assert_eq(plan.total_count(), director.base_enemies)
	assert_almost_eq(plan.hp_scale, 1.0, 0.0001)


func test_total_hp_speeds_up() -> void:
	var gains: Array[float] = []
	for wave: int in range(1, 12):
		gains.append(_plain(wave + 1).total_hp() - _plain(wave).total_hp())
	for i: int in range(1, gains.size()):
		assert_gt(gains[i], gains[i - 1], "each wave adds more HP than the last (wave %d)" % (i + 2))


func test_growth_is_unchanged_early_then_eases_toward_the_late_rate() -> void:
	var early: int = director.taper_from_wave - 1
	assert_almost_eq(director.plan_for(early + 1).hp_scale / director.plan_for(early).hp_scale, director.hp_growth, 0.0001)
	var last_ratio: float = INF
	for wave: int in range(director.taper_from_wave, 40):
		var ratio: float = director.plan_for(wave + 1).hp_scale / director.plan_for(wave).hp_scale
		assert_lt(ratio, last_ratio, "HP growth eases every wave (wave %d)" % wave)
		assert_gt(ratio, director.late_hp_growth, "but never below the late rate")
		last_ratio = ratio
	assert_almost_eq(last_ratio, director.late_hp_growth, 0.01, "close to the late rate by wave 40")


func test_new_kinds_join_on_their_wave() -> void:
	assert_eq(director.plan_for(director.digger_from_wave - 1).counts[EnemyCatalog.DIGGER], 0)
	assert_gt(director.plan_for(director.digger_from_wave).counts[EnemyCatalog.DIGGER], 0)
	assert_eq(director.plan_for(director.flyer_from_wave - 1).counts[EnemyCatalog.FLYER], 0)
	assert_gt(director.plan_for(director.flyer_from_wave).counts[EnemyCatalog.FLYER], 0)


func test_first_ten_waves_bring_only_standard_enemies() -> void:
	# User, 2026-12-17: plain swarm and mediums until wave 10, so the player can get ready.
	for wave: int in range(1, 11):
		for variant: EnemyVariant in director.plan_for(wave).variants:
			if variant.affixes & EnemyVariant.BOSS:
				continue
			assert_true(variant.kind == EnemyCatalog.SWARM or variant.kind == EnemyCatalog.MULTIPIXEL,
				"wave %d: kind %d" % [wave, variant.kind])
			assert_eq(variant.element, ElementCatalog.NONE, "wave %d: no element" % wave)
			assert_eq(variant.size, EnemyVariant.new(variant.kind).size, "wave %d: base size" % wave)
			assert_eq(variant.affixes, 0, "wave %d: no affixes" % wave)


func test_with_multipixels_off_only_bosses_are_bigger_than_a_pixel() -> void:
	# User, 2026-12-22: the horde is single pixels; multipixels are for bosses and rare spawns.
	director.multipixels = false
	var bosses: int = 0
	for wave: int in range(1, 61):
		for variant: EnemyVariant in director.plan_for(wave).variants:
			if variant.has(EnemyVariant.BOSS):
				bosses += 1
				continue
			assert_ne(variant.kind, EnemyCatalog.MULTIPIXEL, "wave %d: no Multipixel kind" % wave)
			assert_eq(variant.size, EnemyVariant.new(variant.kind).size, "wave %d: no grown bodies" % wave)
			if variant.kind != EnemyCatalog.SWARM:
				assert_true(GpuWorld.routes_to_horde(variant), "wave %d: kind %d comes as horde stacks" % [wave, variant.kind])
	assert_eq(bosses, 11, "a boss every 5 waves from W10")


func test_plan_is_the_same_every_time() -> void:
	# The forecast must match what spawns: plans don't depend on randomness.
	assert_eq(director.plan_for(7).counts, director.plan_for(7).counts)


func test_wave_plan_totals() -> void:
	var counts: Array[int] = [10, 2, 1, 0]
	var plan: WavePlan = WavePlan.new(3, counts, 2.0)
	assert_almost_eq(plan.total_hp(), (10 * 1.0 + 2 * 3.0 + 1 * 8.0) * 2.0, 0.001)
	assert_eq(plan.worst_core_damage(), 10 * 1 + 2 * 2 + 1 * 5)


func test_expected_ore_sums_drop_chances_and_caps_at_one() -> void:
	var counts: Array[int] = [20, 10, 5, 0]
	var plan: WavePlan = WavePlan.new(3, counts, 2.0)
	assert_almost_eq(plan.expected_ore(), 20 * 0.05 + 10 * 0.15 + 5 * 0.4, 0.001)
	assert_almost_eq(plan.expected_ore(10.0), 20 * 0.5 + 10 * 1.0 + 5 * 1.0, 0.001)


func test_log_tracks_one_wave() -> void:
	var wave_log: WaveLog = WaveLog.new()
	wave_log.observe_resource(ResourceCatalog.RUBBLE, 100) # Baseline before wave 1: not counted.
	wave_log.add_kills(5) # Before any wave: ignored.
	var counts: Array[int] = [4, 1, 0, 0]
	wave_log.begin(WavePlan.new(1, counts, 1.0))
	wave_log.add_kills(3)
	wave_log.add_core_damage(2)
	wave_log.add_acid_ate(15)
	wave_log.add_acid_ate(5)
	wave_log.observe_resource(ResourceCatalog.RUBBLE, 130)
	wave_log.observe_resource(ResourceCatalog.RUBBLE, 110)
	var record: WaveLog.Record = wave_log.finish(20.0, 4)
	assert_eq(record.kills, 3)
	assert_eq(record.core_damage, 2)
	assert_eq(record.earned[ResourceCatalog.RUBBLE], 30)
	assert_eq(record.spent[ResourceCatalog.RUBBLE], 20)
	assert_eq(record.turrets, 4)
	assert_true(record.ended())
	assert_string_contains(record.summary(), "W1:")
	assert_eq(record.acid_ate, 20, "pile units acid dissolved add up")
	assert_string_contains(record.summary(), "acid ate 20")


func test_log_economy_runs_until_the_next_wave() -> void:
	var wave_log: WaveLog = WaveLog.new()
	wave_log.observe_resource(ResourceCatalog.ORE, 0)
	wave_log.begin(WavePlan.new(1, [], 1.0))
	wave_log.finish(10.0, 1)
	wave_log.observe_resource(ResourceCatalog.ORE, 5) # During the break: still wave 1's record.
	assert_eq(wave_log.current().earned[ResourceCatalog.ORE], 5)
	wave_log.finish(99.0, 9) # A second finish doesn't overwrite the fight's numbers.
	assert_eq(wave_log.current().turrets, 1)
	wave_log.begin(WavePlan.new(2, [], 1.0))
	assert_eq(wave_log.recent_lines(1).size(), 1)
	assert_eq(wave_log.records.size(), 2)


func test_log_shows_the_bases_dps_against_the_expected_curve() -> void:
	# 2026-12-22: the boss curve's yardstick, read from bot runs.
	var wave_log: WaveLog = WaveLog.new()
	wave_log.begin(WavePlan.new(10, [], 1.0))
	var record: WaveLog.Record = wave_log.finish(30.0, 33, [], 120.4, 180.0)
	assert_string_contains(record.summary(), "dps 120 of 180 expected")


func test_log_samples_supply_during_the_fight_only() -> void:
	# 2026-12-23: are turrets starved, is the pool the limit, and how hard does the build rate work?
	var wave_log: WaveLog = WaveLog.new()
	wave_log.sample_supply(5, 10, 0, 100, 1.0, 3) # Before any wave: ignored.
	wave_log.begin(WavePlan.new(3, [], 1.0))
	assert_eq(wave_log.current().supply_summary(), "", "nothing sampled yet")
	wave_log.sample_supply(5, 10, 100, 100, 1.0, 4) # Half starved with a full pool: cut off.
	wave_log.sample_supply(3, 10, 0, 100, 0.5, 2) # 30% starved, pool empty: power.
	wave_log.sample_supply(0, 10, 50, 100, 0.2, 0)
	wave_log.sample_supply(1, 10, 50, 100, 0.95, 0) # 10% is not "starving".
	var record: WaveLog.Record = wave_log.finish(4.0, 10)
	wave_log.sample_supply(10, 10, 0, 100, 1.0, 9) # In the break: ignored.
	assert_eq(record.supply_samples, 4)
	assert_almost_eq(record.starved_peak, 0.5, 0.001)
	assert_eq(record.starved_with_power, 1)
	assert_eq(record.starved_without_power, 1)
	assert_eq(record.pool_empty, 1)
	assert_eq(record.pool_full, 1)
	assert_eq(record.build_full, 2)
	assert_string_contains(record.supply_summary(), "avg 23%, peak 50%")
	assert_string_contains(record.supply_summary(), "blueprints waiting avg 1.5")


func test_log_measures_ammo_burn_and_rubble_sources() -> void:
	var wave_log: WaveLog = WaveLog.new()
	var counts: Array[int] = [4, 1, 0, 0]
	wave_log.begin(WavePlan.new(1, counts, 1.0))
	wave_log.add_ammo(BuildingCatalog.GUN, 3)
	wave_log.add_ammo(BuildingCatalog.GUN, 2)
	wave_log.add_ammo(BuildingCatalog.MORTAR, 1)
	wave_log.observe_flow(ResourceCatalog.RUBBLE, "Salvage", 12)
	wave_log.observe_flow(ResourceCatalog.RUBBLE, "Salvage", 3)
	wave_log.observe_flow(ResourceCatalog.RUBBLE, "Walls", -5) # Spending isn't income.
	wave_log.observe_flow(ResourceCatalog.ORE, "Transmitters", 4) # Only rubble is split by source.
	var mix: Array[int] = [2, 0, 1, 0]
	var record: WaveLog.Record = wave_log.finish(30.0, 3, mix)
	assert_eq(record.ammo_power[BuildingCatalog.GUN], 5)
	assert_eq(record.ammo_power[BuildingCatalog.MORTAR], 1)
	assert_eq(record.rubble_sources, {"Salvage": 15} as Dictionary[String, int])
	assert_string_contains(record.burn_summary(), "riveter 5/2 (2.5 each)")


func test_kill_drops_grow_with_wave_toughness() -> void:
	var counts: Array[int] = [10, 2, 0, 0]
	var plan: WavePlan = WavePlan.new(5, counts, 1.5)
	assert_eq(plan.salvage_of(EnemyCatalog.SWARM), 2, "1 x 1.5 rounds up to 2")
	assert_eq(plan.salvage_of(EnemyCatalog.MULTIPIXEL), 5, "3 x 1.5 = 4.5 rounds up to 5")
	assert_eq(plan.total_salvage(), roundi(10 * 1.5 + 2 * 4.5), "the total is exact (the GPU rounds each kill at random)")


func test_early_waves_are_plain() -> void:
	for variant: EnemyVariant in director.plan_for(2).variants:
		assert_eq(variant.element, ElementCatalog.NONE)
		assert_eq(variant.affixes, 0)
		assert_eq(variant.size, EnemyCatalog.SIZES[variant.kind])


func test_variants_are_the_same_every_time_for_a_run() -> void:
	director.run_seed = 1234
	var a: Array[String] = []
	var b: Array[String] = []
	for variant: EnemyVariant in director.plan_for(15).variants:
		a.append(variant.label())
	for variant: EnemyVariant in director.plan_for(15).variants:
		b.append(variant.label())
	assert_eq(a, b)


func test_late_waves_roll_elements_and_stay_near_the_curve() -> void:
	var elements: int = 0
	for seed_value: int in 20:
		director.run_seed = seed_value
		var plan: WavePlan = director.plan_for(15)
		assert_lte(plan.variants.size(), WavePlan.MAX_VARIANTS)
		var plain_hp: float = 0.0
		for variant: EnemyVariant in plan.variants:
			if variant.element != ElementCatalog.NONE:
				elements += 1
		var plain: WavePlan = WavePlan.new(15, WaveDirector._split(roundi(plan.counts.reduce(
			func(sum: int, n: int) -> int: return sum + n, 0)), director.mix_for(15)), plan.hp_scale)
		plain_hp = plain.total_hp()
		assert_gt(plan.total_hp(), 0.0)
		assert_lt(absf(plan.total_hp() - plain_hp) / plain_hp, 2.0, "variants stay in the curve's range")
	assert_gt(elements, 10, "most late runs roll some elements")


func test_tougher_variants_come_in_fewer_and_are_worth_more() -> void:
	var big: EnemyVariant = EnemyVariant.new(EnemyCatalog.MULTIPIXEL)
	big.size = 4
	big.affixes = EnemyVariant.TOUGH
	assert_almost_eq(big.hp_multiplier(), 4.0 * 1.5, 0.001, "twice the size is four times the area")
	assert_almost_eq(big.max_hp(2.0), 3.0 * 2.0 * 6.0, 0.001)
	assert_almost_eq(big.worth(1.0), 3.0 * 6.0, 0.001)
	assert_lt(big.speed(), EnemyCatalog.SPEEDS[EnemyCatalog.MULTIPIXEL], "bigger is slower")
	assert_eq(big.label(), "0 Multipixel · Lv 1 · Tough · 4 px")


func test_elements_resist_one_type_and_are_weak_to_another() -> void:
	var frost: EnemyVariant = EnemyVariant.new(EnemyCatalog.SWARM)
	frost.element = ElementCatalog.FROST
	assert_eq(frost.resist()[ElementCatalog.BLUDGEON], ElementCatalog.RESISTED)
	assert_eq(frost.resist()[ElementCatalog.BLAST], ElementCatalog.WEAK)
	assert_eq(frost.fire_damage(), ElementCatalog.WEAK)
	var fire: EnemyVariant = EnemyVariant.new(EnemyCatalog.SWARM)
	fire.element = ElementCatalog.FIRE
	assert_eq(fire.fire_damage(), 0.0, "fire mobs don't burn")


func test_early_waves_come_from_one_site_later_ones_from_up_to_max_sites() -> void:
	director.run_seed = 1234
	for wave: int in range(1, director.multi_site_from_wave):
		assert_eq(director.plan_for(wave).sites.size(), 1, "wave %d" % wave)
	var most: int = 0
	for wave: int in range(director.multi_site_from_wave, director.multi_site_from_wave + 40):
		var count: int = director.plan_for(wave).sites.size()
		assert_between(count, 1, director.max_sites, "wave %d" % wave)
		most = maxi(most, count)
	assert_eq(most, director.max_sites, "some later wave uses every site")


func test_a_waves_sites_are_spread_apart_and_the_same_each_time() -> void:
	director.run_seed = 99
	for wave: int in range(1, 40):
		var sites: PackedFloat32Array = director.plan_for(wave).sites
		assert_eq(sites, director.plan_for(wave).sites, "the forecast matches what spawns")
		for i: int in sites.size():
			for j: int in range(i + 1, sites.size()):
				var gap: float = absf(angle_difference(sites[i], sites[j]))
				assert_gte(gap, deg_to_rad(director.site_spacing_degrees) - 0.001, "wave %d" % wave)


func test_sites_are_named_by_compass_direction() -> void:
	assert_eq(WavePlan.direction_name(0.0), "east")
	assert_eq(WavePlan.direction_name(PI / 2.0), "south", "y points down on screen")
	assert_eq(WavePlan.direction_name(-PI / 2.0), "north")
	assert_eq(WavePlan.direction_name(-3.0 * PI / 4.0), "north-west")
	var plan: WavePlan = WavePlan.new(1)
	plan.sites = PackedFloat32Array([-PI / 2.0, PI / 4.0])
	assert_eq(plan.sites_text(), "From the north and south-east")
	plan.sites = PackedFloat32Array([PI])
	assert_eq(plan.sites_text(), "From the west")


# User, 2026-12-15: bigger waves get more time before the next one comes.
func test_bigger_waves_get_more_time() -> void:
	var director: WaveDirector = autofree(WaveDirector.new())
	var small: float = director.timeout_for(director.plan_for(1))
	var big: float = director.timeout_for(director.plan_for(25))
	assert_almost_eq(small, director.wave_timeout + director.timeout_per_enemy * director.plan_for(1).total_count(), 0.01)
	assert_gt(big, small + 20.0, "a wave of hundreds gets well over the base timeout")
	assert_lte(director.timeout_for(director.plan_for(60)), director.wave_timeout_max, "capped")


var _spawned_total: int = 0


# Steps the director [param seconds] in 1 s ticks.
func _run_stream(seconds: int) -> void:
	for i: int in seconds:
		director._physics_process(1.0)


func _count_spawned(counts: Array[int]) -> void:
	for count: int in counts:
		_spawned_total += count


func _sealed_stream() -> void:
	director.spawn_requested.connect(_count_spawned)
	director.start(7)
	director.stream = true # After start (it reads keep_stream); not set_stream, which sets that static.
	director.sources_only = true
	_spawned_total = 0


func test_sealed_stream_levels_rise_but_nothing_spawns() -> void:
	_sealed_stream()
	_run_stream(int(director.first_break_seconds + director.stream_level_seconds * 3.5))
	assert_eq(director.wave, 4, "the level rises while every nest is sealed")
	assert_eq(_spawned_total, 0, "nothing comes out of sealed rock")


func test_opening_a_pocket_after_a_sealed_level_pours_out_a_surge() -> void:
	_sealed_stream()
	watch_signals(director)
	_run_stream(int(director.first_break_seconds + director.stream_level_seconds * 2.5))
	var nests: Dictionary[int, float] = {3: 1.0}
	director.set_nests(nests)
	_run_stream(1)
	assert_signal_emitted(director, "surge_started", "opening after whole sealed levels starts a surge")
	assert_eq(director.sealed_levels, 0)
	_run_stream(int(director.surge_seconds))
	assert_gt(_spawned_total, roundi(director.curve_count(director.wave) * director.surge_size() * 0.8),
		"the surge's enemies came")


# The flow (user, 2026-12-30; #79, DESIGN.md "Enemy flow").
func test_the_flow_goes_through_its_points_and_never_jumps() -> void:
	for i: int in director.flow_minutes.size():
		assert_almost_eq(director.flow_at(director.flow_minutes[i]), director.flow_per_second[i], 0.001,
			"minute %d" % roundi(director.flow_minutes[i]))
	var before: float = director.flow_at(0.0)
	for second: int in range(1, 45 * 60):
		var now: float = director.flow_at(second / 60.0)
		if now < before or now > before * 1.01:
			fail_test("from %.3f to %.3f a second at %d s" % [before, now, second])
			return
		before = now
	pass_test("rises by under 1% a second, past the last point too")


func test_the_flow_brings_about_the_agreed_totals() -> void:
	var total: int = 0
	var by_level: Dictionary[int, int] = {}
	for level: int in range(1, 31):
		total += director.flow_count(level)
		by_level[level] = total
	gut.p("by level 10 / 20 / 30: %d / %d / %d" % [by_level[10], by_level[20], by_level[30]])
	assert_between(by_level[10], 1300, 1700)
	assert_between(by_level[20], 10500, 13500)
	assert_between(by_level[30], 45000, 55000)


func test_a_stream_brings_the_flow_early_and_smoothly() -> void:
	director.surge_gap_min = 10000.0 # The flow alone.
	director.surge_gap_max = 10000.0
	director.boss_every = 0
	director.big_boss_every = 0
	director.spawn_requested.connect(_count_spawned)
	_spawned_total = 0
	director.start(7, 0, true)
	var first: int = -1
	var expected: int = 0
	for second: int in int(director.stream_break_seconds + director.stream_level_seconds * 20):
		director._physics_process(1.0)
		if first < 0 and _spawned_total > 0:
			first = second
	for level: int in range(1, 21):
		expected += director.flow_count(level)
	assert_between(first, 0, 15, "the first enemy is on its way in the first seconds")
	assert_almost_eq(float(_spawned_total), float(expected), expected * 0.03, "what came is what the flow says")


func test_a_stream_plan_shows_the_flows_numbers() -> void:
	director.start(7, 0, true)
	for level: int in [1, 9, 14, 17, 28]: # None a boss level.
		assert_eq(director.plan_for(level).total_count(), director.flow_count(level), "level %d" % level)


func test_a_head_start_begins_further_along_the_flow() -> void:
	director.start(7, 5, true)
	director.skip_break()
	assert_almost_eq(director.flow_minute(), 5.0 * director.stream_level_seconds / 60.0, 0.001)


func test_opening_in_the_first_sealed_level_brings_no_surge() -> void:
	_sealed_stream()
	watch_signals(director)
	_run_stream(int(director.first_break_seconds + director.stream_level_seconds * 0.5))
	var nests: Dictionary[int, float] = {3: 1.0}
	director.set_nests(nests)
	_run_stream(5)
	assert_signal_not_emitted(director, "surge_started")
	assert_eq(director.wave, 1)


func test_no_surge_runs_during_a_boss_level() -> void:
	# User, 2026-12-22: no surges on a boss wave. Bosses every other level, surges due often.
	director.boss_from_wave = 2
	director.boss_every = 2
	director.big_boss_every = 0
	director.surge_gap_min = 30.0
	director.surge_gap_max = 30.0
	director.start(7)
	director.stream = true
	var nests: Dictionary[int, float] = {3: 1.0}
	director.set_nests(nests)
	var surges: int = 0
	var surging_in_boss_level: int = 0
	var was_surging: bool = false
	for second: int in int(director.first_break_seconds + director.stream_level_seconds * 10):
		director._physics_process(1.0)
		var surging: bool = director._surge_left > 0.0
		if surging and not was_surging:
			surges += 1
		if surging and director.is_boss_wave(director.wave):
			surging_in_boss_level += 1
		was_surging = surging
	assert_gt(surges, 2, "surges still come between boss levels")
	assert_eq(surging_in_boss_level, 0, "no surge second falls in a boss level")


func test_a_living_wave_boss_holds_surges_at_most_boss_hold_seconds() -> void:
	# 2026-12-23: a slow boss is still walking when its level ends, so the surge waits for it, but
	# only boss_hold_seconds (user: a stuck boss held surges for good).
	director.boss_every = 0
	director.surge_gap_min = 30.0
	director.surge_gap_max = 30.0
	director.boss_hold_seconds = 120.0
	director.start(7)
	director.stream = true
	var nests: Dictionary[int, float] = {3: 1.0}
	director.set_nests(nests)
	director.boss_alive = true
	var first_surge: int = -1
	var seconds: int = int(director.first_break_seconds + director.stream_level_seconds * 6)
	for second: int in seconds:
		director._physics_process(1.0)
		if first_surge < 0 and director._surge_left > 0.0:
			first_surge = second
	gut.p("first surge at %d s (break %d s)" % [first_surge, roundi(director.first_break_seconds)])
	assert_gt(first_surge, 0, "a surge comes though the boss still lives")
	assert_gt(first_surge, roundi(director.first_break_seconds + director.boss_hold_seconds),
		"not before the hold ran out")


func test_surges_grow_with_the_wave_and_with_kills_that_level_off() -> void:
	# User, 2026-12-23: the wave counts, and kills add a part that levels off.
	director.start(7)
	director.wave = 0
	assert_almost_eq(director.surge_size(), director.surge_size_base, 0.001, "no wave, no kills: the base size")
	director.wave = 10
	var at_w10: float = director.surge_size()
	assert_almost_eq(at_w10, director.surge_size_base + 10.0 * director.surge_size_per_wave, 0.001, "the wave counts")
	director.add_kills(roundi(director.surge_kill_half))
	assert_almost_eq(director.surge_size() - at_w10, director.surge_kill_bonus * 0.5, 0.001,
		"half the kill bonus at surge_kill_half kills")
	director.add_kills(100_000)
	var far: float = director.surge_size() - at_w10
	assert_lt(far, director.surge_kill_bonus, "the kills never add more than the bonus")
	assert_gt(far, director.surge_kill_bonus * 0.95, "but close to it after very many")
	director.start(7)
	assert_eq(director.kills, 0, "a new run starts from no kills")


func test_surge_size_stops_at_its_cap() -> void:
	# User, 2026-12-23: surges at most 5x the level's enemy count.
	director.start(7)
	director.wave = 200
	director.add_kills(1_000_000)
	assert_almost_eq(director.surge_size(), director.surge_size_max, 0.001, "capped")
	assert_almost_eq(director.surge_size_max, 5.0, 0.001)
