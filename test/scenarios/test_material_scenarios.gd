extends ScenarioTest
## The surface materials (phase 3, 2026-12-22; DESIGN.md "Phase 3 as built"): mud slows the
## horde, dry brush burns faster than grass, trunks block and burn and are dug like rock, lava
## burns what crosses it and takes no building, fire melts ice and snow, water cools lava.

const RING_RADIUS: float = 45.0
const SPAWN_AT: Vector2 = Vector2(80.0, 0.0)


func _paint_ring(material: int, brush: int = 3) -> void:
	for i: int in 720:
		world.paint(Vector2i(core_at + Vector2.from_angle(TAU * i / 720.0) * RING_RADIUS), brush, material)


func _fill(area: Rect2i, material: int) -> void:
	for y: int in area.size.y:
		for x: int in area.size.x:
			world.paint(area.position + Vector2i(x, y), 0, material)


func _count(area: Rect2i, material: int) -> int:
	var found: int = 0
	for m: int in world.debug_materials(area):
		if m == material:
			found += 1
	return found


func _area_at(offset: Vector2, half: int) -> Rect2i:
	return Rect2i(Vector2i(core_at + offset) - Vector2i(half, half), Vector2i.ONE * (2 * half + 1))


## Frees the running game, as after_each does, so a test can compare two runs.
func _end_game() -> void:
	main.queue_free()
	main = null
	await get_tree().process_frame
	await get_tree().process_frame


## Seconds until a horde spawned outside a wide ring of [param material] (EMPTY: no ring) first
## reaches the core.
func _arrival_through(material: int) -> float:
	await start_game()
	if material != PixelMaterial.EMPTY:
		_paint_ring(material, 10)
	await run_for(0.5) # Let the flow field see the ring.
	spawn_horde(200, SPAWN_AT)
	var start: float = game_time
	var reached: bool = await run_until(func() -> bool: return core_damage > 0, 40.0)
	assert_true(reached, "the horde got through %s" % PixelMaterial.display_name(material))
	return game_time - start


func test_mud_slows_the_horde() -> void:
	var plain: float = await _arrival_through(PixelMaterial.EMPTY)
	await _end_game()
	var mud: float = await _arrival_through(PixelMaterial.MUD)
	gut.p("first arrival: %.1f s on plain ground, %.1f s through a mud ring" % [plain, mud])
	assert_clearly_more(mud, plain, 1.2, "mud slows the horde")


func test_brush_burns_faster_than_grass() -> void:
	await start_game()
	# Long strips lit at their west ends: how far the fire runs in a short time.
	var brush: Rect2i = Rect2i(Vector2i(core_at) + Vector2i(15, -30), Vector2i(70, 5))
	var grass: Rect2i = Rect2i(Vector2i(core_at) + Vector2i(15, 25), Vector2i(70, 5))
	_fill(brush, PixelMaterial.BRUSH)
	_fill(grass, PixelMaterial.GRASS)
	# The same spark at the west edge of each patch.
	world.paint(Vector2i(brush.position.x, brush.get_center().y), 1, PixelMaterial.FIRE)
	world.paint(Vector2i(grass.position.x, grass.get_center().y), 1, PixelMaterial.FIRE)
	await run_for(0.4)
	var brush_burnt: int = brush.get_area() - _count(brush, PixelMaterial.BRUSH)
	var grass_burnt: int = grass.get_area() - _count(grass, PixelMaterial.GRASS)
	gut.p("burnt in 0.4 s: brush %d, grass %d of %d" % [brush_burnt, grass_burnt, brush.get_area()])
	assert_clearly_more(brush_burnt, grass_burnt, 1.5, "brush burns faster than grass")


func test_trunks_burn() -> void:
	await start_game()
	var stand: Rect2i = _area_at(Vector2(40.0, 0.0), 4)
	_fill(stand, PixelMaterial.WOOD)
	await run_for(0.2)
	var before: int = _count(stand, PixelMaterial.WOOD)
	world.paint(Vector2i(stand.position.x - 1, stand.get_center().y), 2, PixelMaterial.FIRE)
	await run_for(6.0)
	var left: int = _count(stand, PixelMaterial.WOOD)
	gut.p("trunk pixels %d -> %d after 6 s" % [before, left])
	assert_lt(left, before, "fire spread into the trunks")


func test_trunks_block_the_horde() -> void:
	await start_game()
	_paint_ring(PixelMaterial.WOOD)
	await run_for(0.5)
	spawn_horde(200, SPAWN_AT)
	await run_for(15.0)
	assert_eq(core_damage, 0, "a closed ring of trunks keeps walkers out")


func test_a_gun_digs_marked_trunks() -> void:
	await start_game()
	var stand: Rect2i = _area_at(Vector2(30.0, 0.0), 4)
	_fill(stand, PixelMaterial.WOOD)
	await run_for(0.2)
	actions.mark_stone(stand, true)
	var before: int = _count(stand, PixelMaterial.WOOD)
	assert_gt(place_built(Vector2(14.0, 0.0), BuildingCatalog.GUN), BuildingLayout.NO_BUILDING, "the gun stands")
	await run_for(15.0)
	var left: int = _count(stand, PixelMaterial.WOOD)
	gut.p("marked trunk pixels %d -> %d" % [before, left])
	assert_lt(left, before - 10, "the gun dug into the marked trunks")


func test_lava_burns_the_horde_crossing_it() -> void:
	await start_game()
	_paint_ring(PixelMaterial.LAVA)
	await run_for(0.5)
	spawn_horde(300, SPAWN_AT)
	await run_for(20.0)
	gut.p("kills with no turret, only a lava ring: %d (core damage %d)" % [kills, core_damage])
	assert_gt(kills, 20, "lava killed walkers crossing it")


func test_nothing_is_built_on_lava() -> void:
	await start_game()
	var pool: Rect2i = _area_at(Vector2(40.0, 0.0), 2)
	_fill(pool, PixelMaterial.LAVA)
	var open_spot: Vector2 = core_at + Vector2(-40.5, 0.5)
	var lava_spot: Vector2 = core_at + Vector2(40.5, 0.5)
	await run_for(2.5) # The masks are read back about once a second.
	assert_true(actions.can_place(open_spot), "open ground takes a building")
	assert_false(actions.can_place(lava_spot), "lava takes none")


func test_fire_melts_ice_and_snow() -> void:
	await start_game()
	var ice: Rect2i = _area_at(Vector2(40.0, -25.0), 4)
	var snow: Rect2i = _area_at(Vector2(40.0, 25.0), 4)
	_fill(ice, PixelMaterial.ICE)
	_fill(snow, PixelMaterial.SNOW)
	world.paint(Vector2i(ice.get_center()), 3, PixelMaterial.FIRE)
	world.paint(Vector2i(snow.get_center()), 3, PixelMaterial.FIRE)
	await run_for(1.5)
	var melted: int = _count(ice, PixelMaterial.WATER)
	gut.p("ice: %d water, %d ice left; snow: %d left, %d water" % [melted, _count(ice, PixelMaterial.ICE),
		_count(snow, PixelMaterial.SNOW), _count(snow, PixelMaterial.WATER)])
	assert_gt(melted, 0, "fire melted ice into water")
	assert_lt(_count(snow, PixelMaterial.SNOW), snow.get_area() - 5, "fire melted snow")


func test_water_cools_lava_into_rock() -> void:
	await start_game()
	var pool: Rect2i = _area_at(Vector2(40.0, 0.0), 4)
	_fill(pool, PixelMaterial.LAVA)
	world.paint(Vector2i(pool.get_center()), 2, PixelMaterial.WATER)
	await run_for(1.5)
	var rock: int = _count(pool, PixelMaterial.STONE)
	gut.p("stone where water met lava: %d" % rock)
	assert_gt(rock, 0, "water cooled lava into rock")
