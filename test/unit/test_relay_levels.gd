extends GutTest
## RelayLevels: transmitters level up from the packets they move, widening their links.


func test_levels_double_in_cost() -> void:
	assert_eq(RelayLevels.level_of(0.0), 0)
	assert_eq(RelayLevels.level_of(RelayLevels.XP_BASE - 1.0), 0)
	assert_eq(RelayLevels.level_of(RelayLevels.XP_BASE), 1)
	assert_eq(RelayLevels.level_of(RelayLevels.xp_for(3)), 3)
	assert_almost_eq(RelayLevels.xp_for(2), RelayLevels.XP_BASE * 3.0, 0.001)
	assert_eq(RelayLevels.level_of(1.0e9), RelayLevels.MAX_LEVEL, "capped at the max level")


func test_each_level_widens_links() -> void:
	assert_almost_eq(RelayLevels.capacity_scale(0), 1.0, 0.001)
	assert_almost_eq(RelayLevels.capacity_scale(RelayLevels.MAX_LEVEL), 2.0, 0.001, "the max level doubles a link")
