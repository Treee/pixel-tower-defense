extends GutTest
## FrameStats: per-part percentiles over frames, for the scenario tests' performance checks.


func test_percentiles_per_part() -> void:
	var stats: FrameStats = FrameStats.new()
	for usec: int in [1000, 2000, 3000, 4000, 10000]:
		stats.add({&"dispatch": usec}, usec * 2)
	assert_eq(stats.frame_count(), 5)
	assert_almost_eq(stats.median_ms(&"dispatch"), 3.0, 0.001)
	assert_almost_eq(stats.max_ms(&"dispatch"), 10.0, 0.001)
	assert_almost_eq(stats.p95_ms(&"dispatch"), 10.0, 0.001, "5 frames: the 95th percentile is the worst")
	assert_almost_eq(stats.mean_ms(&"dispatch"), 4.0, 0.001)
	assert_almost_eq(stats.median_ms(FrameStats.FRAME), 6.0, 0.001)


func test_a_part_missing_from_a_frame_counts_as_zero() -> void:
	var stats: FrameStats = FrameStats.new()
	stats.add({&"bot": 5000})
	stats.add({}) # The bot didn't think this frame.
	stats.add({&"network": 2000}) # Shows up late: zero before.
	assert_almost_eq(stats.mean_ms(&"bot"), 5.0 / 3.0, 0.001)
	assert_almost_eq(stats.median_ms(&"network"), 0.0, 0.001)
	assert_almost_eq(stats.max_ms(&"network"), 2.0, 0.001)
	assert_false(stats.parts().has(FrameStats.FRAME), "no frame times given, none sampled")


func test_unknown_part_is_zero_and_report_lists_costliest_first() -> void:
	var stats: FrameStats = FrameStats.new()
	assert_eq(stats.median_ms(&"nothing"), 0.0)
	stats.add({&"small": 200, &"big": 9000})
	var lines: PackedStringArray = stats.report().split("\n")
	assert_true(lines[1].begins_with("big"), lines[1])
	assert_true(lines[2].begins_with("small"), lines[2])
