extends GutTest
## The day cycle: the sun rises in the west and sets in the east, the moon lights the night.

var _day: DayCycle


func before_each() -> void:
	_day = DayCycle.new()
	add_child_autofree(_day)


func test_the_sun_rises_in_the_west() -> void:
	var sun: Vector3 = _day.sun_direction(0.25)
	assert_almost_eq(sun.x, -1.0, 0.01, "at sunrise the light comes from the west (-x)")
	assert_almost_eq(sun.z, 0.0, 0.01, "on the horizon")


func test_the_sun_sets_in_the_east() -> void:
	var sun: Vector3 = _day.sun_direction(0.75)
	assert_almost_eq(sun.x, 1.0, 0.01, "at sunset the light comes from the east (+x)")
	assert_almost_eq(sun.z, 0.0, 0.01)


func test_noon_sun_is_high_in_the_north() -> void:
	var sun: Vector3 = _day.sun_direction(0.5)
	assert_almost_eq(sun.x, 0.0, 0.01)
	assert_lt(sun.y, 0.0, "leans north (toward the top of the map)")
	assert_gt(sun.z, 0.7, "high up")
	assert_almost_eq(_day.sun_height(0.5), 1.0, 0.01)


func test_the_moon_lights_the_night_from_above() -> void:
	assert_lt(_day.sun_direction(0.0).z, 0.0, "the sun is down at midnight")
	assert_gt(_day.light_direction(0.0).z, 0.7, "the moon is high")
	assert_gt(_day.light_direction(0.9).z, 0.0, "the light always comes from above")


func test_night_is_darker_and_bluer_than_day() -> void:
	var noon: Color = _day.light_color(0.5)
	var midnight: Color = _day.light_color(0.0)
	assert_gt(noon.a, midnight.a, "the sun is stronger than the moon")
	assert_gt(_day.ambient(0.5).get_luminance(), _day.ambient(0.0).get_luminance(), "brighter sky by day")
	assert_gt(_day.ambient(0.0).b, _day.ambient(0.0).r, "night sky is blue")


func test_direct_light_fades_out_at_the_horizon() -> void:
	assert_almost_eq(_day.light_color(0.25).a, 0.0, 0.01, "no direct light right at sunrise")
	assert_almost_eq(_day.light_color(0.75).a, 0.0, 0.01, "nor at sunset")


func test_time_runs_on_and_wraps() -> void:
	_day.day_length = 10.0
	_day.time_of_day = 0.95
	_day._process(1.0)
	assert_almost_eq(_day.time_of_day, 0.05, 0.001)


func test_buildings_glow_only_at_night() -> void:
	assert_almost_eq(_day.glow(0.5).a, 0.0, 0.001, "no glow at noon")
	assert_almost_eq(_day.glow(0.0).a, _day.glow_strength, 0.001, "full glow at midnight")
	assert_between(_day.glow(0.72).a, 0.01, _day.glow_strength - 0.01, "rising before sunset")


func test_night_share_runs_from_day_to_night() -> void:
	assert_almost_eq(_day.night_share(0.5), 0.0, 0.001, "noon")
	assert_almost_eq(_day.night_share(0.0), 1.0, 0.001, "midnight")
