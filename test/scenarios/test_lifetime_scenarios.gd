extends ScenarioTest
## The player's lifetime totals (LifetimeProgress) and test runs: kills made here must not reach
## them.


func test_kills_in_a_test_run_stay_out_of_the_players_totals() -> void:
	var kills_before: int = Lifetime.kills
	var worth_before: float = Lifetime.worth
	await start_game()
	place_built(Vector2(12, 0), BuildingCatalog.GUN)
	spawn(enemy(EnemyCatalog.SWARM), 10, Vector2(24, 0))
	var killed: bool = await run_until(func() -> bool: return kills >= 5, 20.0)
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
