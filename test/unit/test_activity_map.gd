extends GutTest
## ActivityMap: heat where the fighting is, fading with a half-life; hot spots for the bot.


func test_heat_adds_up_in_its_cell_and_fades_by_half_life() -> void:
	var map: ActivityMap = ActivityMap.new(128, 16.0, 10.0)
	map.add(Vector2(20, 20), 30.0)
	map.add(Vector2(25, 25), 10.0)
	assert_almost_eq(map.heat_at(Vector2(17, 30)), 40.0, 0.001, "same 16 px cell")
	assert_eq(map.heat_at(Vector2(40, 20)), 0.0)
	map.fade(10.0)
	assert_almost_eq(map.heat_at(Vector2(20, 20)), 20.0, 0.001, "half after one half-life")


func test_heat_outside_the_world_is_ignored() -> void:
	var map: ActivityMap = ActivityMap.new(64, 16.0)
	map.add(Vector2(-5, 10), 50.0)
	map.add(Vector2(70, 10), 50.0)
	assert_eq(map.max_heat(), 0.0)


func test_hot_spots_hottest_first_spaced_and_over_the_floor() -> void:
	var map: ActivityMap = ActivityMap.new(256, 16.0)
	map.add(Vector2(40, 40), 100.0)
	map.add(Vector2(56, 40), 60.0) # Next cell: too close to the first to be its own front.
	map.add(Vector2(200, 200), 50.0)
	map.add(Vector2(200, 40), 5.0) # Under the floor.
	var spots: Array[Vector2] = map.hot_spots(4, 10.0, 0.1, 40.0)
	assert_eq(spots.size(), 2)
	assert_lt(spots[0].distance_to(Vector2(46, 40)), 8.0, "the first sits between its two hot cells, toward the hotter")
	assert_lt(spots[1].distance_to(Vector2(200, 200)), 12.0)
	assert_eq(map.hot_spots(1, 10.0, 0.1, 40.0).size(), 1, "at most count")
	assert_eq(map.hot_spots(4, 10.0, 0.9, 40.0).size(), 1, "share of the hottest")


func test_heat_near_sums_cells_in_reach() -> void:
	var map: ActivityMap = ActivityMap.new(128, 16.0)
	map.add(Vector2(40, 40), 10.0)
	map.add(Vector2(56, 40), 5.0)
	map.add(Vector2(120, 120), 7.0)
	assert_almost_eq(map.heat_near(Vector2(40, 40), 20.0), 15.0, 0.001)
