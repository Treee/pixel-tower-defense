extends ScenarioTest
## The pixel horde, phase A (docs/pixel_horde_plan.md): stacks flow down the flow field to the
## core without losing or doubling anyone, press on and bite buildings in their way, and stay
## cheap on the GPU at 1024² with many alive.

## GPU budget for the horde's passes at 200k alive (1024²), ms per tick.
const HORDE_BUDGET_MS: float = 3.0


# The core can't fall during these tests (the horde does damage, it is not what's measured).
func _tough_core() -> void:
	run_state.core_hp = 100000000


func test_horde_reaches_the_core_and_nobody_is_lost() -> void:
	await start_game()
	_tough_core()
	world.spawn_horde(core_at + Vector2(0, -120), 3000)
	await run_for(1.0)
	var spawned: int = world.horde_spawned_total
	assert_between(spawned, 2700, 3300, "about 3000 spawned")
	var reached: bool = await run_until(func() -> bool: return world.horde_core_total > 0, 20.0)
	assert_true(reached, "the horde reached the core")
	await run_for(2.0)
	# The counters run a tick or two behind the cells, so read both after the spawn settles.
	var census: Dictionary[String, int] = world.debug_horde()
	await next_frame()
	var balance: int = census["enemies"] + world.horde_core_total
	assert_almost_eq(balance, world.horde_spawned_total, 300, "spawned = alive + reached the core (%d alive, %d core, %d spawned)"
		% [census["enemies"], world.horde_core_total, world.horde_spawned_total])
	assert_gt(core_damage, 0, "the core took damage from the horde")
	assert_lt(census["biggest"], 256, "no stack holds more than the cap")


func test_horde_bites_a_building_in_its_way() -> void:
	await start_game()
	_tough_core()
	# The core sealed in a wall ring whose only gate is one transmitter, north: the horde must
	# press on it (with a way round, the flow field leads round the building).
	var gate: int = place_built(Vector2(0, -30), BuildingCatalog.TRANSMITTER)
	var slots: Array[int] = [gate]
	for i: int in 720:
		var spot: Vector2 = Vector2.from_angle(TAU * i / 720.0) * 30.0
		if absf(spot.x) > 4.0 or spot.y > 0.0:
			world.paint(Vector2i(core_at + spot), 1, PixelMaterial.WALL)
	await run_for(0.5)
	world.spawn_horde(core_at + Vector2(0, -90), 6000)
	await run_for(8.0)
	var bitten: int = 0
	for slot: int in slots:
		var info: BuildingInfo = buildings.info(slot)
		if info.hp < info.max_hp:
			bitten += 1
	assert_gt(bitten, 0, "the horde bit the buildings in its way")


func test_horde_perf_at_scale() -> void:
	await start_game()
	_tough_core()
	world.time_passes = true
	for count: int in [20000, 200000]:
		world.kill_all()
		await run_for(0.2)
		# Spread over eight spots far from the core, so the crowd is still on its way.
		for i: int in 8:
			world.spawn_horde(core_at + Vector2.from_angle(TAU * i / 8.0) * 380.0, int(count / 8.0))
		await run_for(3.0)
		var stats: FrameStats = await measure(3.0)
		var horde_ms: float = world.pass_ms.get("horde", -1.0)
		gut.p("horde %d spawned, %d alive: GPU %.2f ms/tick; CPU frame median %.2f ms"
			% [world.horde_spawned_total, world.horde_alive, horde_ms, stats.median_ms(FrameStats.FRAME)])
		assert_gt(world.horde_alive, count * 0.8, "most of the %d are alive" % count)
		assert_between(horde_ms, 0.0, HORDE_BUDGET_MS, "horde passes under budget at %d" % count)
