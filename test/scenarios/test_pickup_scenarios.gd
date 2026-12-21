extends ScenarioTest
## Transmitters picking up drops (2026-12-17, user: "a resource dropped should never be
## duplicated"; extractors until 2026-12-21). Transmitters with overlapping reach run side by
## side on the GPU; each must only count what it really took off the ground.

## Past the core's own pickup, which on blank maps reaches the whole hollow (BLANK_HOLLOW).
const PATCH_AT: Vector2 = Vector2(BLANK_HOLLOW + 50.0, 0.0)
const PATCH_RADIUS: int = 4
const UNITS_PER_PIXEL: int = 4


func test_drops_lying_on_the_ground_keep_their_units() -> void:
	await start_game()
	var center: Vector2i = Vector2i(core_at + PATCH_AT)
	world.paint(center, PATCH_RADIUS, PixelMaterial.ESSENCE + UNITS_PER_PIXEL * 256)
	await run_for(0.2)
	var dropped: int = world.debug_debris_totals()["essence_units"]
	await run_for(10.0)
	var lying: int = world.debug_debris_totals()["essence_units"]
	gut.p("dropped %d, lying after 10 s %d" % [dropped, lying])
	assert_eq(lying, dropped, "no units appear or vanish on the ground")


func test_overlapping_transmitters_never_count_a_drop_twice() -> void:
	await start_game()
	var collected: Array[int] = [0]
	world.essence_collected.connect(func(units: int) -> void: collected[0] += units)
	var center: Vector2i = Vector2i(core_at + PATCH_AT)
	world.paint(center, PATCH_RADIUS, PixelMaterial.ESSENCE + UNITS_PER_PIXEL * 256)
	await run_for(0.2)
	var dropped: int = world.debug_debris_totals()["essence_units"]
	assert_gt(dropped, 100, "the essence patch was painted")
	# A ring of transmitters, every one reaching the whole patch (link range 24 > 8 + 4).
	var placed: int = 0
	for i: int in 6:
		var offset: Vector2 = PATCH_AT + Vector2.from_angle(TAU * i / 6.0) * 8.0
		if place_built(offset, BuildingCatalog.TRANSMITTER) != BuildingLayout.NO_BUILDING:
			placed += 1
	assert_gt(placed, 2, "several transmitters share the patch")
	# Waits without reading the world back each frame (a sync readback per frame would slow the
	# run down to a crawl): 6 transmitters at 10 units/s clear ~200 units in a few seconds.
	await run_for(10.0)
	var left: int = world.debug_debris_totals()["essence_units"]
	gut.p("placed %d transmitters, dropped %d, collected %d, left %d" % [placed, dropped, collected[0], left])
	assert_eq(left, 0, "the transmitters siphoned the whole patch")
	assert_eq(collected[0], dropped, "every essence unit counted exactly once")
