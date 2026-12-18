extends GutTest
## FrameCosts (2026-12-15): per-frame CPU totals for the lag spike log.


func test_parts_add_up_and_take_starts_a_new_frame() -> void:
	FrameCosts.take()
	FrameCosts.add(&"a", Time.get_ticks_usec() - 2000)
	FrameCosts.add(&"a", Time.get_ticks_usec() - 1000)
	FrameCosts.add(&"b", Time.get_ticks_usec() - 600)
	var costs: Dictionary[StringName, int] = FrameCosts.take()
	assert_between(costs[&"a"], 3000, 4000)
	assert_true(FrameCosts.take().is_empty(), "taken: the next frame starts at zero")


func test_describe_lists_the_biggest_first_and_skips_small_parts() -> void:
	var costs: Dictionary[StringName, int] = {&"bot": 42100, &"buildings": 3000, &"hud": 100}
	assert_eq(FrameCosts.describe(costs), "bot 42.1 ms, buildings 3.0 ms")
	assert_eq(FrameCosts.describe({}), "no CPU part over 0.5 ms")
