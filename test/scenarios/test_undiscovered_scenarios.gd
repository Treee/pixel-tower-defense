extends ScenarioTest
## Undiscovered ground that is black (#50): the UI says nothing about ground never seen, ground
## seen before stays known, and with the setting off everything is told as usual.

## Out of the core's sight, inside the arena.
const FAR: Vector2 = Vector2(76.0, 0.0)
const CORE_SIGHT: float = 40.0

var _probe: ProbeResult


func _spot(offset: Vector2) -> Vector2:
	return (core_at + offset).floor() + Vector2(0.5, 0.5)


# What the probe finds at [param offset].
func _look(offset: Vector2) -> ProbeResult:
	main.probe_by_mouse = false
	world.probe_at = _spot(offset)
	world.probing = true
	await run_for(0.3)
	return _probe


func _start_with_far_vent() -> void:
	# A small hollow: the core always sees a little past its rim.
	await start_game(true, false, func(game: Main) -> void:
		(game.get_node("GpuWorld") as GpuWorld).core_sight = CORE_SIGHT, 20.0)
	run_state.add(ResourceCatalog.RUBBLE, 1000, "Test")
	world.probe_read.connect(func(result: ProbeResult) -> void: _probe = result)
	world.place_vent(Vector2i(core_at + FAR), VentSpot.Gas.POISON, 0.0)
	await run_for(2.5)


func test_black_ground_gives_nothing_away_until_seen() -> void:
	await _start_with_far_vent()
	main.set_undiscovered_black(true)
	for kind: int in [BuildingCatalog.GUN, BuildingCatalog.EXTRACTOR]:
		assert_eq(actions.refusal(_spot(FAR), [], kind), "Undiscovered ground")
		assert_eq(actions.build(_spot(FAR), kind), BuildingLayout.NO_BUILDING, "nothing goes there")
	assert_false(actions.paint_wall(Vector2i(_spot(FAR))), "no walls either")
	assert_eq(actions.refusal(_spot(Vector2(20, 0)), [], BuildingCatalog.GUN), "", "in sight nothing changes")
	assert_eq(WorldText.ground(await _look(FAR), true), WorldText.undiscovered())
	assert_null(main._alert_spot(_spot(FAR)), "an alert doesn't point there")
	# Seen once, then out of sight again.
	var scout: int = place_built(FAR + Vector2(-12, 0), BuildingCatalog.GUN)
	assert_ne(scout, BuildingLayout.NO_BUILDING)
	assert_true(await run_until(func() -> bool: return actions.is_visible(_spot(FAR)), 5.0), "the gun sees it")
	assert_true((await _look(FAR)).is_discovered())
	actions.sell([scout] as Array[int])
	assert_true(await run_until(func() -> bool: return not actions.is_visible(_spot(FAR)), 5.0), "out of sight again")
	await run_for(2.0)
	assert_false(actions.is_hidden(_spot(FAR)), "still known")
	assert_eq(actions.refusal(_spot(FAR), [], BuildingCatalog.GUN), "Only an extractor goes on a vent")
	assert_ne(WorldText.ground(await _look(FAR), true), WorldText.undiscovered(), "named as last seen")


func test_known_map_tells_as_before() -> void:
	await _start_with_far_vent()
	assert_false(actions.is_hidden(_spot(FAR)))
	assert_eq(actions.refusal(_spot(FAR), [], BuildingCatalog.GUN), "Only an extractor goes on a vent")
	assert_eq(actions.refusal(_spot(FAR), [], BuildingCatalog.EXTRACTOR), "Not in sight")
	assert_eq(actions.vent_gas(_spot(FAR)), VentSpot.Gas.POISON)
	assert_eq(WorldText.ground(await _look(FAR))["title"], "Unexplored")
