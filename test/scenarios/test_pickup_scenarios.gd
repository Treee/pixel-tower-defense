extends ScenarioTest
## Transmitters picking up drops (2026-12-17, user: "a resource dropped should never be
## duplicated"; extractors until 2026-12-21). Transmitters with overlapping reach run side by
## side on the GPU; each must only count what it really took off the ground.

## Where the essence patch lies (the core's own pickup is off in tests).
const PATCH_AT: Vector2 = Vector2(60.0, 0.0)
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


func test_a_wave_boss_pays_its_essence() -> void:
	# User, 2026-12-22: bosses give essence. The W10 boss, held still beside the core, shot down
	# by Riveters; its shards land in the core's hollow and the core picks them up.
	core_pickup = true
	await start_game()
	var boss: EnemyVariant = waves.boss_for(10, RandomNumberGenerator.new())
	boss.element = ElementCatalog.NONE
	assert_gt(boss.essence, 0, "a wave boss carries essence")
	var target: Vector2 = Vector2(12.0, 0.0) # Well inside the core's pickup, shards spill round it.
	await spawn_still(boss, target)
	for spot: Vector2 in [Vector2(10.0, -10.0), Vector2(10.0, 10.0), Vector2(24.0, -10.0), Vector2(24.0, 10.0)]:
		assert_gt(place_built(spot, BuildingCatalog.GUN), BuildingLayout.NO_BUILDING, "a Riveter stands")
	var died: bool = await run_until(func() -> bool: return kills > 0, 90.0)
	assert_true(died, "the Riveters killed the boss")
	var paid: bool = await run_until(func() -> bool:
		return run_state.amount_of(ResourceCatalog.ESSENCE) >= boss.essence, 30.0)
	gut.p("kills %d, essence %d of %d" % [kills, run_state.amount_of(ResourceCatalog.ESSENCE), boss.essence])
	assert_gt(kills, 0, "the boss died")
	assert_true(paid, "its essence reached the core")
	assert_eq(run_state.amount_of(ResourceCatalog.ESSENCE), boss.essence, "no more than it carried")
