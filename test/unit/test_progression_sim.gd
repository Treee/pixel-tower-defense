extends GutTest
## ProgressionSim: the model that paces the road to a billion kills.


func _sim() -> ProgressionSim:
	return ProgressionSim.new(ProgressionSettings.new())


func test_wave_curve_matches_the_wave_director() -> void:
	var director: WaveDirector = autofree(WaveDirector.new())
	var sim: ProgressionSim = _sim()
	# The director's planned count already has variants in (a tough variant comes in fewer),
	# so compare with its curve: base × the growth of every wave before.
	var count_scale: float = 1.0
	for wave: int in range(1, 61):
		if wave > 1:
			count_scale *= director.growth_after(wave - 1, director.count_growth, director.late_count_growth, director.count_taper)
		assert_eq(sim.uncapped_count(wave), roundi(director.base_enemies * count_scale), "count at W%d" % wave)
	for wave: int in [1, 2, 7, 8, 9, 20, 40, 60]:
		var plan: WavePlan = director.plan_for(wave)
		assert_almost_eq(sim.hp_scale(wave), plan.hp_scale, plan.hp_scale * 1e-5, "HP scale at W%d" % wave)


func test_settings_defaults_match_the_wave_director() -> void:
	var director: WaveDirector = autofree(WaveDirector.new())
	var knobs: ProgressionSettings = ProgressionSettings.new()
	for knob: String in ["base_enemies", "count_growth", "hp_growth", "taper_from_wave", "late_count_growth", "late_hp_growth",
			"count_taper", "hp_taper", "break_seconds", "spawn_seconds", "wave_timeout", "timeout_per_enemy", "wave_timeout_max"]:
		assert_eq(knobs.get(knob), director.get(knob), knob)


func test_count_is_capped_without_overflow() -> void:
	var sim: ProgressionSim = _sim()
	assert_eq(sim.enemy_count(200), sim.settings.count_cap)
	assert_eq(sim.enemy_count(2000), sim.settings.count_cap, "far past the int range of the uncapped count")


func test_worth_and_hp_follow_the_tier() -> void:
	var knobs: ProgressionSettings = ProgressionSettings.new()
	knobs.smooth_hp = false
	var sim: ProgressionSim = ProgressionSim.new(knobs)
	var step: int = knobs.wave_tier_step
	assert_eq(sim.tier(1), 0)
	assert_eq(sim.tier(step), 0)
	assert_eq(sim.tier(step + 1), 1)
	assert_eq(sim.tier(2 * step + 1), 2)
	assert_almost_eq(sim.worth(2 * step + 1), pow(knobs.worth_per_tier, 2), 1e-6)
	var wave: int = 2 * step + 1
	var expected: float = sim.enemy_count(wave) * knobs.mean_enemy_hp * sim.hp_scale(wave) * pow(knobs.hp_per_tier, 2)
	assert_almost_eq(sim.wave_hp(wave), expected, expected * 1e-6)


func test_smooth_hp_meets_the_stepped_hp_on_tier_boundaries() -> void:
	var stepped: ProgressionSettings = ProgressionSettings.new()
	stepped.smooth_hp = false
	var smooth: ProgressionSettings = stepped.duplicate() as ProgressionSettings
	smooth.smooth_hp = true
	var wave: int = stepped.wave_tier_step + 1
	var a: float = ProgressionSim.new(stepped).wave_hp(wave)
	assert_almost_eq(ProgressionSim.new(smooth).wave_hp(wave), a, a * 1e-6)
	assert_gt(ProgressionSim.new(smooth).wave_hp(wave - 1), ProgressionSim.new(stepped).wave_hp(wave - 1), "smooth HP is higher just before a step")


func test_calibration_puts_the_empty_tree_wall_at_the_target() -> void:
	var knobs: ProgressionSettings = ProgressionSettings.new()
	knobs.calibrate_wall = 40
	var sim: ProgressionSim = ProgressionSim.new(knobs)
	assert_eq(sim.wall(ProgressionSim.TechTree.new()), 41, "beats W40, loses W41")


func test_more_damage_never_makes_a_run_shallower() -> void:
	var sim: ProgressionSim = _sim()
	var last_wall: int = 0
	for level: int in range(0, 12, 2):
		var tree: ProgressionSim.TechTree = ProgressionSim.TechTree.new()
		tree.levels[ProgressionSim.Track.DAMAGE] = level
		var reached: int = sim.wall(tree, 5000)
		assert_true(reached >= last_wall, "damage level %d walls at W%d (before: W%d)" % [level, reached, last_wall])
		last_wall = reached


func test_spending_buys_the_cheapest_level_first() -> void:
	var sim: ProgressionSim = _sim()
	var tree: ProgressionSim.TechTree = ProgressionSim.TechTree.new()
	tree.points = sim.track_cost(ProgressionSim.Track.DAMAGE, 0)
	sim.spend(tree, 0)
	assert_eq(tree.levels[ProgressionSim.Track.DAMAGE], 1)
	assert_almost_eq(tree.points, 0.0, 1e-6)


func test_a_ring_caps_levels_and_banks_the_rest_until_an_ascension() -> void:
	var knobs: ProgressionSettings = ProgressionSettings.new()
	knobs.levels_per_ring = 1
	var sim: ProgressionSim = ProgressionSim.new(knobs)
	var tree: ProgressionSim.TechTree = ProgressionSim.TechTree.new()
	tree.points = 1e12
	sim.spend(tree, 1000)
	assert_eq(Array(tree.levels), [1, 1, 1, 1], "one level a track in the first ring")
	assert_gt(tree.points, 1e11, "the rest is banked")
	tree.ascensions = 1
	sim.spend(tree, 1000)
	assert_eq(Array(tree.levels), [2, 2, 2, 2], "the next ring opens one more")


func test_ascensions_open_at_their_kills_and_spike_damage_and_worth() -> void:
	var knobs: ProgressionSettings = ProgressionSettings.new()
	knobs.ascend_at = [1e4, 1e5]
	knobs.ascension_damage = 2.0
	knobs.ascension_worth = 3.0
	var sim: ProgressionSim = ProgressionSim.new(knobs)
	assert_eq(sim.ascensions_open(9999.0), 0)
	assert_eq(sim.ascensions_open(1e5), 2)
	var tree: ProgressionSim.TechTree = ProgressionSim.TechTree.new()
	var before_dps: float = sim.dps(10, tree)
	var before_worth: float = sim.kill_worth(10, tree, 0)
	tree.ascensions = 1
	assert_almost_eq(sim.dps(10, tree), before_dps * 2.0, before_dps * 1e-6)
	assert_almost_eq(sim.kill_worth(10, tree, 0), before_worth * 3.0, before_worth * 1e-6)


func test_a_campaign_ascends_once_per_restart_in_order() -> void:
	var knobs: ProgressionSettings = ProgressionSettings.new()
	knobs.goal_kills = 1e7
	knobs.ascend_at = [1e3, 1e4, 1e5]
	var campaign: ProgressionSim.Campaign = ProgressionSim.new(knobs).play()
	assert_eq(campaign.runs[0].kills > 1e5, true, "the first run passes every gate")
	assert_eq(campaign.ascension_hours.size(), mini(3, campaign.runs.size() - 1), "but ascends only once per restart")
	var ring: int = 0
	for run: ProgressionSim.RunResult in campaign.runs:
		assert_eq(run.ring, ring, "run %d" % run.number)
		if run.ascended:
			ring += 1


func test_holding_at_the_wall_ends_runs_only_by_ascending() -> void:
	var knobs: ProgressionSettings = ProgressionSettings.new()
	knobs.goal_kills = 1e8
	knobs.hold_at_wall = true
	knobs.ascend_at = [2e6, 1e7, 3e7]
	var campaign: ProgressionSim.Campaign = ProgressionSim.new(knobs).play()
	assert_true(campaign.reached_goal)
	assert_eq(campaign.runs.size(), 4, "one run per ring")
	for run: ProgressionSim.RunResult in campaign.runs.slice(0, -1):
		assert_true(run.ascended, "run %d ascended" % run.number)
		assert_false(run.lost, "run %d held instead of losing" % run.number)
	var held: float = 0.0
	for run: ProgressionSim.RunResult in campaign.runs:
		held += run.held_hours
	assert_gt(held, 0.0, "some time was spent holding at a wall")


func test_the_default_preset_loads() -> void:
	var knobs: ProgressionSettings = load("res://game/data/progression_default.tres") as ProgressionSettings
	assert_not_null(knobs)
	assert_true(knobs.hold_at_wall)
	assert_eq(knobs.ascend_at.size(), 9)


func test_start_track_waits_for_a_best_wave_to_skip_to() -> void:
	var sim: ProgressionSim = _sim()
	var tree: ProgressionSim.TechTree = ProgressionSim.TechTree.new()
	tree.levels[ProgressionSim.Track.START] = 4
	assert_eq(sim.start_wave(tree, 0), 1, "nothing reached yet: start at W1")
	assert_eq(sim.start_wave(tree, 1000), 1 + 4 * sim.settings.start_waves_per_level)
	assert_eq(sim.start_wave(tree, 20), 1 + floori(20 * sim.settings.start_share_of_best), "never past the share of the best wave")


func test_ladder_is_ten_a_decade_then_ten_blocks() -> void:
	var ladder: Array[ProgressionSim.Milestone] = ProgressionSim.ladder()
	assert_eq(ladder.size(), 60, "50 from 1k to 80M, 100M, then 200M..1B")
	assert_eq(ladder[0].kills, 1e3)
	assert_eq(ladder[0].rarity, ProgressionSim.Rarity.RARE)
	assert_eq(ladder[1].kills, 1.2e3)
	assert_eq(ladder[1].rarity, ProgressionSim.Rarity.COMMON)
	assert_eq(ladder[3].rarity, ProgressionSim.Rarity.UNCOMMON, "2k")
	assert_eq(ladder[7].rarity, ProgressionSim.Rarity.UNCOMMON, "5k")
	var epics: Array[float] = []
	for milestone: ProgressionSim.Milestone in ladder:
		if milestone.rarity == ProgressionSim.Rarity.EPIC:
			epics.append(milestone.kills)
	assert_eq(epics, [1e6, 1e7, 1e8] as Array[float])
	assert_eq(ladder[-1].kills, 1e9)
	assert_eq(ladder[-1].rarity, ProgressionSim.Rarity.LEGENDARY)
	for index: int in range(1, ladder.size()):
		assert_gt(ladder[index].kills, ladder[index - 1].kills, "rising at %d" % index)


func test_a_campaign_reaches_the_goal_with_rising_hours() -> void:
	var knobs: ProgressionSettings = ProgressionSettings.new()
	knobs.goal_kills = 1e7
	var campaign: ProgressionSim.Campaign = ProgressionSim.new(knobs).play()
	assert_true(campaign.reached_goal)
	assert_gt(campaign.kills, 1e7 - 1.0)
	var last: float = 0.0
	for hit: ProgressionSim.MilestoneHit in campaign.hits:
		assert_true(hit.hours >= last, "%s at %.2f h" % [ProgressionSim.short_number(hit.milestone.kills), hit.hours])
		last = hit.hours
	assert_eq(campaign.hits[-1].milestone.kills, 1e7, "stops at the goal")


func test_short_numbers() -> void:
	assert_eq(ProgressionSim.short_number(950.0), "950")
	assert_eq(ProgressionSim.short_number(1200.0), "1.2k")
	assert_eq(ProgressionSim.short_number(3e6), "3M")
	assert_eq(ProgressionSim.short_number(1e9), "1B")
