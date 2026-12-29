extends ScenarioTest
## Turrets dig the rock the player marks, and transmitters pick up what it drops (user,
## 2026-12-18: "turrets breaking rock should be the only source of rubble and ore with
## transmitters picking up what is near").

## A block of stone east of the core, half of it marked: a gun between it and the core.
const BLOCK_AT: Vector2 = Vector2(30.0, 0.0)
const BLOCK_HALF: int = 4
const GUN_AT: Vector2 = Vector2(14.0, 0.0)


func _paint_block() -> Rect2i:
	var center: Vector2i = Vector2i(core_at + BLOCK_AT)
	var block: Rect2i = Rect2i(center - Vector2i(BLOCK_HALF, BLOCK_HALF), Vector2i.ONE * (2 * BLOCK_HALF + 1))
	for y: int in block.size.y:
		for x: int in block.size.x:
			world.paint(block.position + Vector2i(x, y), 0, PixelMaterial.STONE)
	return block


func _count(area: Rect2i, material: int) -> int:
	var found: int = 0
	for m: int in world.debug_materials(area):
		if m == material:
			found += 1
	return found


func test_a_gun_digs_only_the_marked_half() -> void:
	await start_game()
	var block: Rect2i = _paint_block()
	await run_for(0.2)
	# The near (west) half is marked; the far half must stay.
	var near: Rect2i = Rect2i(block.position, Vector2i(BLOCK_HALF + 1, block.size.y))
	var far: Rect2i = Rect2i(block.position + Vector2i(BLOCK_HALF + 1, 0), Vector2i(BLOCK_HALF, block.size.y))
	actions.mark_stone(near, true)
	var marked_before: int = _count(near, PixelMaterial.STONE)
	var far_before: int = _count(far, PixelMaterial.STONE)
	assert_gt(place_built(GUN_AT, BuildingCatalog.GUN), BuildingLayout.NO_BUILDING, "the gun stands")
	await run_for(25.0)
	var marked_left: int = _count(near, PixelMaterial.STONE)
	var far_left: int = _count(far, PixelMaterial.STONE)
	gut.p("marked stone %d -> %d, unmarked %d -> %d" % [marked_before, marked_left, far_before, far_left])
	assert_lt(marked_left, marked_before - 10, "the gun dug into the marked stone")
	assert_eq(far_left, far_before, "unmarked stone is left alone")


## Marks the whole block, puts a [param kind] facing it and returns the stone broken in
## 15 s (the pulse, reaching only 10 px, stands right by the block).
func _dug_by(kind: int) -> int:
	await start_game()
	var block: Rect2i = _paint_block()
	await run_for(0.2)
	actions.mark_stone(block, true)
	var before: int = _count(block, PixelMaterial.STONE)
	# The short-reach Drill, Emitter and Sprayer stand close to the block.
	var close: bool = kind == BuildingCatalog.RAIL or kind == BuildingCatalog.PULSE or kind == BuildingCatalog.FLAME
	var at: Vector2 = BLOCK_AT - Vector2(BLOCK_HALF + 6.0, 0.0) if close else GUN_AT
	assert_gt(place_built(at, kind), BuildingLayout.NO_BUILDING, "%s stands" % BuildingCatalog.NAMES[kind])
	await run_for(15.0)
	var left: int = _count(block, PixelMaterial.STONE)
	gut.p("%s: marked stone %d -> %d" % [BuildingCatalog.NAMES[kind], before, left])
	return before - left


func test_the_drill_digs() -> void:
	assert_gt(await _dug_by(BuildingCatalog.RAIL), 0)


func test_the_charge_digs() -> void:
	assert_gt(await _dug_by(BuildingCatalog.MORTAR), 0)


func test_the_emitter_digs() -> void:
	assert_gt(await _dug_by(BuildingCatalog.PULSE), 0)


func test_the_sprayer_digs_a_little() -> void:
	# DESIGN.md "Sprayer": it digs like every turret, but it isn't a digging tool.
	assert_gt(await _dug_by(BuildingCatalog.FLAME), 0)


## Railgun penetration (user, 2026-12-18), kept by the Drill: a beam pierces rock by its damage,
## fading with distance and getting dearer with every pixel bored, so one pulse only goes a
## little way. Wear stays in the rock, so pulse after pulse the tunnel grows, but never past the
## beam's full length (18 px since 2026-12-23; was 16). Here a Drill holds a tough enemy standing in front of an unmarked
## wall 10-33 px away: the beam runs on into the wall.
func test_a_drill_pierces_unmarked_rock_but_only_so_far() -> void:
	await start_game()
	const RAIL_AT: Vector2 = Vector2(14.0, 0.0)
	var wall: Rect2i = Rect2i(Vector2i(core_at + RAIL_AT) + Vector2i(10, -5), Vector2i(24, 11))
	for y: int in wall.size.y:
		for x: int in wall.size.x:
			world.paint(wall.position + Vector2i(x, y), 0, PixelMaterial.STONE)
	await spawn_still(enemy(EnemyCatalog.MULTIPIXEL), RAIL_AT + Vector2(6.0, 0.0), 400)
	assert_gt(place_built(RAIL_AT, BuildingCatalog.RAIL), BuildingLayout.NO_BUILDING, "the Drill stands")
	await run_for(20.0)
	# Columns 0-3 of the wall are 10-13 px from the Drill; columns 9+ are 19 px or more (the
	# wall is 11 rows tall, so its corners are a little farther).
	var near: Rect2i = Rect2i(wall.position, Vector2i(4, wall.size.y))
	var far: Rect2i = Rect2i(wall.position + Vector2i(9, 0), Vector2i(wall.size.x - 9, wall.size.y))
	var near_broken: int = near.get_area() - _count(near, PixelMaterial.STONE)
	var far_broken: int = far.get_area() - _count(far, PixelMaterial.STONE)
	gut.p("kills %d, near wall broken %d of %d, far wall broken %d of %d"
		% [kills, near_broken, near.get_area(), far_broken, far.get_area()])
	assert_eq(kills, 0, "the target lived through the test")
	assert_gt(near_broken, 0, "the beam pierces unmarked rock behind its target")
	assert_eq(far_broken, 0, "but never opens rock past its reach")


func test_a_transmitter_picks_up_rubble_and_ships_it_to_the_core() -> void:
	await start_game()
	var center: Vector2i = Vector2i(core_at + Vector2(40.0, 0.0))
	world.paint(center, 3, PixelMaterial.RUBBLE + 4 * 256)
	await run_for(0.2)
	var dropped: int = world.debug_debris_totals()["units"]
	assert_gt(dropped, 50, "the rubble patch was painted")
	var before: int = rubble()
	assert_gt(place_built(Vector2(20.0, 0.0), BuildingCatalog.TRANSMITTER), BuildingLayout.NO_BUILDING, "linked to the core")
	assert_gt(place_built(Vector2(40.0, 6.0), BuildingCatalog.TRANSMITTER), BuildingLayout.NO_BUILDING, "by the patch")
	await run_for(20.0)
	var left: int = world.debug_debris_totals()["units"]
	var gained: int = rubble() - before
	gut.p("dropped %d, left %d, core gained %d" % [dropped, left, gained])
	assert_lt(float(left), dropped * 0.25, "the transmitter picked up most of the patch")
	assert_gt(float(gained), dropped * 0.5, "and shipped it to the core")


## Digging uphill (user, 2026-12-28, #33): a turret digs marked rock on its own terrace and one
## terrace (TerrainSettings.TIER_LEVELS) up, whatever its sight line says; higher rock is too high.
## The turret's ground, in levels: the bottom of tier 1.
const LOW: float = 4.0
## The ground rises here (px east of the core), between the turret and the block.
const RISE_AT: float = 25.0


# Ground at LOW, and from RISE_AT east at [param near] levels, climbing evenly to [param far] at
# the block's far edge.
func _raise_ground(near: float, far: float) -> void:
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(world_px * world_px * 8)
	var block_end: float = BLOCK_AT.x + BLOCK_HALF
	for x: int in world_px:
		var out: float = x + 0.5 - core_at.x
		var h: float = LOW if out < RISE_AT else lerpf(near, far, clampf(inverse_lerp(RISE_AT, block_end, out), 0.0, 1.0))
		for y: int in world_px:
			var at: int = (y * world_px + x) * 8
			bytes.encode_float(at, h)
			bytes.encode_float(at + 4, h)
	world.debug_set_heights(bytes)


# A turret of [param kind] below the marked block on ground from [param near] to [param far]
# levels: the damage it did to the rock in 8 s, in rock hit points (the Sprayer takes longer than
# that to break a pixel).
func _dug_uphill_by(kind: int, near: float, far: float) -> float:
	await start_game()
	_raise_ground(near, far)
	var block: Rect2i = _paint_block()
	await run_for(0.2)
	actions.mark_stone(block, true)
	var before: int = _count(block, PixelMaterial.STONE)
	var close: bool = kind != BuildingCatalog.GUN and kind != BuildingCatalog.MORTAR
	var at: Vector2 = BLOCK_AT - Vector2(BLOCK_HALF + 6.0, 0.0) if close else GUN_AT
	assert_gt(place_built(at, kind), BuildingLayout.NO_BUILDING, "%s stands" % BuildingCatalog.NAMES[kind])
	await run_for(8.0)
	var left: int = _count(block, PixelMaterial.STONE)
	var dug: float = (before - left) * PixelMaterial.rock_hp(PixelMaterial.STONE) + world.debug_rock_wear(block)
	gut.p("%s, ground %.1f to %.1f: marked stone %d -> %d, %.1f HP dug" % [BuildingCatalog.NAMES[kind], near, far,
		before, left, dug])
	return dug


# What the hover readout says about the marked rock at the block's far (east) edge.
func _hover_block() -> ProbeResult:
	main.probe_by_mouse = false
	world.probe_at = (core_at + BLOCK_AT + Vector2(BLOCK_HALF, 0.0)).floor() + Vector2(0.5, 0.5)
	world.probing = true
	await run_for(0.3)
	world.probing = false
	return main._last_probe


func test_every_turret_digs_through_ground_rising_one_terrace() -> void:
	for kind: int in [BuildingCatalog.GUN, BuildingCatalog.RAIL, BuildingCatalog.MORTAR, BuildingCatalog.PULSE,
			BuildingCatalog.FLAME]:
		assert_gt(await _dug_uphill_by(kind, LOW + 2.0, LOW + 7.5), 0.0, "%s digs uphill" % BuildingCatalog.NAMES[kind])


func test_no_turret_digs_two_terraces_up() -> void:
	const UP: float = LOW + 2.0 * TerrainSettings.TIER_LEVELS
	for kind: int in [BuildingCatalog.GUN, BuildingCatalog.RAIL, BuildingCatalog.MORTAR, BuildingCatalog.PULSE,
			BuildingCatalog.FLAME]:
		assert_eq(await _dug_uphill_by(kind, UP, UP), 0.0, "%s leaves it" % BuildingCatalog.NAMES[kind])


func test_marked_rock_out_of_reach_says_it_is_too_high() -> void:
	await _dug_uphill_by(BuildingCatalog.GUN, LOW + 8.0, LOW + 8.0)
	assert_true((await _hover_block()).too_high, "two terraces up")
	await _dug_uphill_by(BuildingCatalog.FLAME, LOW + 7.5, LOW + 7.5)
	var reached: ProbeResult = await _hover_block()
	assert_eq(reached.material, PixelMaterial.STONE, "the weak digger has not got that far")
	assert_false(reached.too_high, "one terrace up")
