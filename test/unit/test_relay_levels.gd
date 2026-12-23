extends GutTest
## RelayLevels: transmitters level up from the build power they put in, raising their build rate.


func test_levels_double_in_cost() -> void:
	assert_eq(RelayLevels.level_of(0.0), 0)
	assert_eq(RelayLevels.level_of(RelayLevels.XP_BASE - 1.0), 0)
	assert_eq(RelayLevels.level_of(RelayLevels.XP_BASE), 1)
	assert_eq(RelayLevels.level_of(RelayLevels.xp_for(3)), 3)
	assert_almost_eq(RelayLevels.xp_for(2), RelayLevels.XP_BASE * 3.0, 0.001)
	assert_eq(RelayLevels.level_of(1.0e9), RelayLevels.MAX_LEVEL, "capped at the max level")


func test_each_level_raises_the_build_rate() -> void:
	assert_almost_eq(RelayLevels.build_scale(0, 0.2), 1.0, 0.001)
	assert_almost_eq(RelayLevels.build_scale(RelayLevels.MAX_LEVEL, 0.2), 2.0, 0.001, "five levels at +20% double it")
