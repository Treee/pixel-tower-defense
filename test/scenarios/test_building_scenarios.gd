extends ScenarioTest
## Building in a real game: what placing costs, what the network builds, what selling gives
## back, and where the player's rules refuse a spot.

const GUN_SPOT: Vector2 = Vector2(20, 0)


func test_a_gun_costs_its_rubble_and_the_network_builds_it() -> void:
	await start_game()
	var before: int = rubble()
	var slot: int = build_at(GUN_SPOT, BuildingCatalog.GUN)
	assert_ne(slot, BuildingLayout.NO_BUILDING, "a gun fits next to the core")
	assert_eq(rubble(), before - BuildingCatalog.RUBBLE_COSTS[BuildingCatalog.GUN], "placing paid the rubble cost")
	assert_false(buildings.layout.is_built(slot), "placed as a blueprint")
	assert_eq(actions_named(&"build").size(), 1, "the build was logged")
	var built: bool = await run_until(func() -> bool: return buildings.layout.is_built(slot), 30.0)
	assert_true(built, "the core's build power finished it (%.1f s)" % game_time)
	gut.p("Gun built %.1f game s after the start (%d frames rendered, %d real ms)" % [game_time,
		Engine.get_process_frames(), Time.get_ticks_msec()])


func test_selling_gives_the_placement_cost_back() -> void:
	await start_game()
	var before: int = rubble()
	var slot: int = build_at(GUN_SPOT, BuildingCatalog.GUN)
	var refund: int = actions.sell([slot])
	assert_eq(refund, BuildingCatalog.RUBBLE_COSTS[BuildingCatalog.GUN])
	assert_eq(rubble(), before, "back where it started")
	assert_false(buildings.layout.has(slot))


func test_the_player_rules_refuse_bad_spots() -> void:
	await start_game(false) # The cocoon map: rock to be refused.
	assert_eq(actions.refusal(core_at + Vector2(1, 0)), "Too close to the core")
	var slot: int = build_at(GUN_SPOT, BuildingCatalog.GUN)
	assert_eq(actions.refusal(core_at + GUN_SPOT + Vector2(2, 0)), "Too close to another building")
	assert_eq(build_at(GUN_SPOT + Vector2(2, 0), BuildingCatalog.GUN), BuildingLayout.NO_BUILDING)
	# Far outside the hollow the cocoon is solid rock (the tunnel aside).
	var rock_found: bool = false
	for angle: float in [0.4, 1.2, 2.0, 2.8, 3.6, 4.4, 5.2, 6.0]:
		if actions.refusal(core_at + Vector2.from_angle(angle) * 110.0) == "Rock in the way":
			rock_found = true
			break
	assert_true(rock_found, "rock refuses buildings")
	assert_true(buildings.layout.has(slot))


func test_generators_cost_more_each() -> void:
	await start_game()
	run_state.add(ResourceCatalog.RUBBLE, 1000)
	var first_price: int = buildings.placement_cost(BuildingCatalog.GENERATOR)
	assert_ne(build_at(Vector2(0, 25), BuildingCatalog.GENERATOR), BuildingLayout.NO_BUILDING)
	var second_price: int = buildings.placement_cost(BuildingCatalog.GENERATOR)
	assert_gt(second_price, first_price, "the next generator costs more")
	assert_eq(actions_named(&"build")[0]["cost"], first_price)


func test_locked_turrets_cant_be_built() -> void:
	keep_locks = true
	await start_game()
	var locked: int = -1
	for kind: int in BuildingCatalog.TURRET_KINDS:
		if not run_state.is_unlocked(kind):
			locked = kind
			break
	if locked < 0:
		pass_test("every turret starts unlocked")
		return
	run_state.add(ResourceCatalog.RUBBLE, 1000)
	assert_eq(build_at(GUN_SPOT, locked), BuildingLayout.NO_BUILDING, "%s is locked" % BuildingCatalog.NAMES[locked])
