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
