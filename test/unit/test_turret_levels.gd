extends GutTest
## Turret levels from XP (damage dealt): thresholds, bonuses, and XP surviving a move.


func test_levels_need_double_the_xp_each_time() -> void:
	assert_eq(TurretLevels.level_of(0.0), 0)
	assert_eq(TurretLevels.level_of(49.9), 0)
	assert_eq(TurretLevels.level_of(50.0), 1)
	assert_eq(TurretLevels.level_of(149.0), 1)
	assert_eq(TurretLevels.level_of(150.0), 2)
	assert_eq(TurretLevels.level_of(350.0), 3)
	assert_almost_eq(TurretLevels.xp_for(4), 750.0, 0.001)


func test_level_stops_at_the_max() -> void:
	assert_eq(TurretLevels.level_of(1.0e9), TurretLevels.MAX_LEVEL)


func test_bonuses_grow_per_level() -> void:
	assert_almost_eq(TurretLevels.damage_scale(0), 1.0, 0.0001)
	assert_almost_eq(TurretLevels.damage_scale(3), 1.3, 0.0001)
	assert_almost_eq(TurretLevels.rate_scale(2), 1.1, 0.0001)


func test_a_moved_turret_keeps_its_xp() -> void:
	var state: RunState = autofree(RunState.new())
	state.reset()
	var buildings: Buildings = autofree(Buildings.new())
	buildings.setup(state, Vector2(64, 64), 4.0)
	var slot: int = buildings.place(Vector2(76, 64), BuildingCatalog.GUN)
	buildings._deliver_power(slot, BuildingCatalog.COSTS[BuildingCatalog.GUN])
	buildings._xp[slot] = 160.0
	watch_signals(buildings)
	var slots: Array[int] = [slot]
	buildings.move(slots, Vector2(0, 6))
	var params: Array = get_signal_parameters(buildings, "building_built")
	assert_eq(params[5], 160.0, "XP is re-uploaded")
	assert_eq(buildings.level_of(slot), 2)
