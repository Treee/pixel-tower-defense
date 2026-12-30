extends ScenarioTest
## The player's lifetime totals (LifetimeProgress) and test runs: kills made here must not reach
## them.


func test_kills_in_a_test_run_stay_out_of_the_players_totals() -> void:
	var kills_before: int = Lifetime.kills
	var worth_before: float = Lifetime.worth
	await start_game()
	place_built(Vector2(12, 0), BuildingCatalog.GUN)
	spawn(enemy(EnemyCatalog.SWARM), 10, Vector2(24, 0))
	var killed: bool = await run_until(func() -> bool: return kills >= 1, 20.0)
	assert_true(killed, "the gun kills enemies (%d)" % kills)
	assert_eq(Lifetime.kills, kills_before)
	assert_eq(Lifetime.worth, worth_before)


func test_reaching_a_milestone_mid_run_frees_its_turret_at_once() -> void:
	keep_locks = true
	var lifetime: LifetimeProgress = autofree(LifetimeProgress.new())
	lifetime.set_multiplier(&"test", 1000.0)
	await start_game(true, false, func(game: Main) -> void: game.lifetime = lifetime)
	assert_false(run_state.is_unlocked(BuildingCatalog.RAIL))
	place_built(Vector2(12, 0), BuildingCatalog.GUN)
	spawn(enemy(EnemyCatalog.SWARM), 10, Vector2(24, 0))
	var free: bool = await run_until(func() -> bool: return run_state.is_unlocked(BuildingCatalog.RAIL), 20.0)
	assert_true(free, "the drill is free at 2k worth (%d kills)" % lifetime.kills)
	assert_true(main.hud.floating.milestone_popup.visible, "and the pop-up says so")


func test_a_run_starts_with_the_turrets_its_milestones_gave() -> void:
	keep_locks = true
	var lifetime: LifetimeProgress = autofree(LifetimeProgress.new())
	lifetime.add_kills(5_000)
	await start_game(true, false, func(game: Main) -> void: game.lifetime = lifetime)
	assert_true(run_state.is_unlocked(BuildingCatalog.RAIL))
	assert_true(run_state.is_unlocked(BuildingCatalog.MORTAR))
	assert_false(run_state.is_unlocked(BuildingCatalog.PULSE), "not reached yet")
	assert_false(main.hud.floating.milestone_popup.visible, "no pop-up for what was reached before")


func test_tech_levels_work_at_once_and_in_the_next_run() -> void:
	var path: String = "user://test_tech_scenario.cfg"
	var lifetime: LifetimeProgress = autofree(LifetimeProgress.new())
	lifetime.load_from(path)
	lifetime.add_kills(1_000_000)
	var hand_in: Callable = func(game: Main) -> void: game.lifetime = lifetime
	await start_game(true, false, hand_in)
	var power_before: float = buildings.power_rate()
	assert_eq(waves.wave, 0)
	for track: TechCatalog.Track in TechCatalog.Track.values():
		assert_true(actions.buy_tech(track), TechCatalog.NAMES[track])
	var damage: float = TechCatalog.scale(TechCatalog.Track.DAMAGE, 1)
	assert_almost_eq(world.turret_damage_scale[BuildingCatalog.GUN], damage, 0.001)
	assert_almost_eq(buildings.power_rate(), power_before * TechCatalog.scale(TechCatalog.Track.ECONOMY, 1), 0.001)
	assert_eq(waves.wave, 0, "the head start waits for the next run")
	main.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

	lifetime = autofree(LifetimeProgress.new())
	lifetime.load_from(path) # As after closing the game.
	await start_game(true, false, hand_in)
	assert_almost_eq(world.turret_damage_scale[BuildingCatalog.GUN], damage, 0.001)
	assert_eq(waves.wave, TechCatalog.waves_skipped(1), "it begins later")
	assert_gt(run_state.amount_of(ResourceCatalog.RUBBLE), run_state.start_rubble, "with rubble for it")
	for file: String in [path, path + LifetimeProgress.BACKUP]:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(file)


func test_damage_tech_makes_a_riveter_hit_harder() -> void:
	var plain: float = await _first_hit(0)
	var teched: float = await _first_hit(TechCatalog.max_level())
	assert_clearly_more(teched, plain, 1.5, "a hit at Damage %d" % TechCatalog.max_level())


# What a Riveter's first hit takes from a still enemy at Damage [param level].
func _first_hit(level: int) -> float:
	var lifetime: LifetimeProgress = autofree(LifetimeProgress.new())
	lifetime.load_from("user://test_tech_unused.cfg")
	lifetime._tech[TechCatalog.Track.DAMAGE] = level
	await start_game(true, false, func(game: Main) -> void: game.lifetime = lifetime)
	place_built(Vector2(12, 0), BuildingCatalog.GUN)
	var target: EnemyVariant = enemy(EnemyCatalog.MULTIPIXEL)
	target.fixed_hp = 500.0
	await spawn_still(target, Vector2(26, 0))
	await follow_enemy(Vector2(26, 0))
	await run_until(func() -> bool: return followed_hits().size() > 0, 15.0)
	var hits: Array = followed_hits()
	assert_gt(hits.size(), 0, "it was hit")
	main.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	return absf(hits[0]) if not hits.is_empty() else 0.0
