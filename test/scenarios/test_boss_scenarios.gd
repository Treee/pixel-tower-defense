extends ScenarioTest
## Boss ends (2026-12-23): the GPU says when a boss dies or reaches the core, and with how much
## HP (GpuWorld.boss_ended, for the wave log), and which variant slots hold a living boss
## (GpuWorld.wave_boss_alive: the wave director holds surges while one lives).

var _ends: Array[Dictionary] = []


func _on_boss_ended(slot: int, reached_core: bool, hp_left: float) -> void:
	_ends.append({"slot": slot, "core": reached_core, "hp": hp_left})


func _plain_boss() -> EnemyVariant:
	var boss: EnemyVariant = waves.boss_for(10, RandomNumberGenerator.new())
	boss.element = ElementCatalog.NONE
	return boss


func test_a_boss_reaching_the_core_reports_its_hp_left() -> void:
	_ends.clear() # GUT keeps one instance for the whole file.
	await start_game()
	world.boss_ended.connect(_on_boss_ended)
	var boss: EnemyVariant = _plain_boss()
	spawn(boss, 1, Vector2(30.0, 0.0), 10)
	var seen: bool = await run_until(func() -> bool: return world.wave_boss_alive(), 5.0)
	assert_true(seen, "the walking boss counts as a living wave boss")
	var ended: bool = await run_until(func() -> bool: return not _ends.is_empty(), 30.0)
	assert_true(ended, "its end was reported")
	if not ended:
		return
	gut.p("end %s, max HP %d, core -%d" % [_ends[0], roundi(boss.fixed_hp), core_damage])
	assert_true(_ends[0]["core"], "it reached the core")
	assert_almost_eq(float(_ends[0]["hp"]), boss.fixed_hp, boss.fixed_hp * 0.05, "untouched, with its full HP")
	assert_eq(world.variant_in_slot(_ends[0]["slot"]), boss, "the slot names the boss")
	await run_for(0.2)
	assert_false(world.wave_boss_alive(), "no living boss after it")


func test_a_slow_boss_keeps_its_record_when_later_waves_load() -> void:
	# 2026-12-23: waves alternate halves of the variant table; the W10 boss, still walking when
	# W12 loaded into its half, turned into an ordinary W12 enemy. Bosses now have own slots.
	_ends.clear() # GUT keeps one instance for the whole file.
	await start_game()
	world.boss_ended.connect(_on_boss_ended)
	var boss: EnemyVariant = _plain_boss()
	var wave_ten: Array[EnemyVariant] = [boss]
	world.set_variants(wave_ten, 1.0, 10)
	world.spawn_mode = GpuWorld.SpawnMode.POINT
	world.spawn_at = core_at + Vector2(30.0, 0.0)
	var one: Array[int] = [1]
	world.queue_spawns(one)
	var seen: bool = await run_until(func() -> bool: return world.wave_boss_alive(), 5.0)
	assert_true(seen, "the boss walks")
	var filler: Array[EnemyVariant] = [enemy(EnemyCatalog.SWARM), enemy(EnemyCatalog.SWARM), enemy(EnemyCatalog.SWARM)]
	world.set_variants(filler, 1.0, 11)
	world.set_variants(filler, 1.0, 12) # Loads into W10's half of the table.
	var ended: bool = await run_until(func() -> bool: return not _ends.is_empty(), 30.0)
	assert_true(ended, "its end was still reported as a boss's")
	if not ended:
		return
	gut.p("end %s, max HP %d" % [_ends[0], roundi(boss.fixed_hp)])
	assert_eq(world.variant_in_slot(_ends[0]["slot"]), boss, "still the W10 boss")
	assert_almost_eq(float(_ends[0]["hp"]), boss.fixed_hp, boss.fixed_hp * 0.05, "with its own HP")


func test_a_killed_boss_reports_a_kill() -> void:
	_ends.clear() # GUT keeps one instance for the whole file.
	await start_game()
	world.boss_ended.connect(_on_boss_ended)
	await spawn_still(_plain_boss(), Vector2(16.0, 0.0), 10)
	for spot: Vector2 in [Vector2(14.0, -10.0), Vector2(14.0, 10.0), Vector2(28.0, -10.0), Vector2(28.0, 10.0)]:
		assert_gt(place_built(spot, BuildingCatalog.GUN), BuildingLayout.NO_BUILDING, "a Riveter stands")
	var ended: bool = await run_until(func() -> bool: return not _ends.is_empty(), 90.0)
	assert_true(ended, "its end was reported")
	if not ended:
		return
	gut.p("end %s" % _ends[0])
	assert_false(_ends[0]["core"], "it died out in the field")
	assert_eq(_ends.size(), 1, "one boss, one end")
