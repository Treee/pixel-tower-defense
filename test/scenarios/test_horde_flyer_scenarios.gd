extends ScenarioTest
## Pixel horde phase E, flyers (DESIGN.md "Phase E answers"): flyer stacks are the answer to a
## walled-in core: they fly over walls and buildings straight in, natural rock still stops them,
## and the Sprayer can't reach them while the other turrets can.

const RING_RADIUS: float = 30.0
const SPAWN: Vector2 = Vector2(0, -90)
## A turret beside the lane east of the core and where the flock starts (as in the horde tests).
const TURRET_SPOT: Vector2 = Vector2(18, 8)
const FLOCK_SPOT: Vector2 = Vector2(64, 0)
const TURRET_NAMES: Dictionary[int, String] = {BuildingCatalog.GUN: "Riveter", BuildingCatalog.FLAME: "Sprayer"}


# A bigger arena: flocks start 90 px out.
func before_each() -> void:
	arena = 256


func _tough_core() -> void:
	run_state.core_hp = 100000000


func _flyer() -> EnemyVariant:
	return enemy(EnemyCatalog.FLYER)


# A closed ring of [param material] round the core, [param brush] the paint radius.
func _ring(material: int, brush: int) -> void:
	for i: int in 720:
		world.paint(Vector2i(core_at + Vector2.from_angle(TAU * i / 720.0) * RING_RADIUS), brush, material)


func test_flyers_cross_a_wall_ring_that_stops_walkers() -> void:
	await start_game()
	_tough_core()
	_ring(PixelMaterial.WALL, 1)
	await run_for(1.0) # The fields settle round the ring.
	spawn_horde_of(_flyer(), 300, SPAWN)
	var started: float = game_time
	await run_until(func() -> bool: return world.horde_core_total > 0, 15.0)
	var first_s: float = game_time - started
	var crossed: bool = await run_until(func() -> bool: return world.horde_core_total >= 100, 15.0)
	var census: Dictionary[String, int] = world.debug_horde()
	gut.p("flyers: first at the core after %.1f s (%.0f px), %d reached it after %.1f s, %d alive, biggest stack %d"
		% [first_s, SPAWN.length(), world.horde_core_total, game_time - started,
			census["enemies"], census["biggest"]])
	assert_true(crossed, "the flock flew over the wall ring to the core (%d)" % world.horde_core_total)
	assert_lte(census["biggest"], HordeLayer.FLYER_CAP, "no flyer stack holds more than its cap")
	main.queue_free()
	main = null
	await get_tree().process_frame
	await get_tree().process_frame

	await start_game()
	_tough_core()
	_ring(PixelMaterial.WALL, 1)
	await run_for(1.0)
	spawn_horde(600, SPAWN)
	await run_for(10.0)
	gut.p("walkers: %d reached the core" % world.horde_core_total)
	assert_eq(world.horde_core_total, 0, "plain stacks can't cross the walls")


func test_flyers_pass_over_a_packed_ground_stream() -> void:
	await start_game()
	_tough_core()
	_ring(PixelMaterial.WALL, 1)
	await run_for(1.0)
	# Walkers pile up against the north of the ring, right on the flock's way in.
	spawn_horde(3000, Vector2(0, -45))
	await run_for(3.0)
	spawn_horde_of(_flyer(), 300, SPAWN)
	var started: float = game_time
	var crossed: bool = await run_until(func() -> bool: return world.horde_core_total >= 100, 15.0)
	var census: Dictionary[String, int] = world.debug_horde()
	gut.p("flyers over a packed stream: %d reached the core after %.1f s; %d walkers, %d flyers alive"
		% [world.horde_core_total, game_time - started, census["ground"], census["air"]])
	assert_true(crossed, "the flock flew over the crowd and the wall (%d)" % world.horde_core_total)
	assert_gt(census["ground"], 2000, "the walkers are still held at the wall")


func test_rock_stops_flyers() -> void:
	await start_game()
	_tough_core()
	_ring(PixelMaterial.STONE, 3)
	await run_for(1.0)
	spawn_horde_of(_flyer(), 300, SPAWN)
	await run_for(10.0)
	var census: Dictionary[String, int] = world.debug_horde()
	gut.p("flyers vs rock: %d reached the core, %d alive" % [world.horde_core_total, census["enemies"]])
	assert_eq(world.horde_core_total, 0, "natural rock blocks flyers")
	assert_gt(census["enemies"], 250, "they are still out there, held by the rock")


# Flyers killed by one armed turret of [param kind] in a few seconds of a flock streaming past.
func _flyer_kills_by(kind: int) -> int:
	await start_game()
	_tough_core()
	var slot: int = place_built(TURRET_SPOT, kind)
	assert_ne(slot, BuildingLayout.NO_BUILDING, "the turret fits")
	await run_until(func() -> bool: return buildings.info(slot).ammo > 0.0, 20.0)
	spawn_horde_of(_flyer(), 300, FLOCK_SPOT)
	await run_for(8.0)
	var killed: int = world.horde_killed_total
	gut.p("%s: %d killed, %d reached the core" % [TURRET_NAMES[kind], killed, world.horde_core_total])
	main.queue_free()
	main = null
	await get_tree().process_frame
	await get_tree().process_frame
	return killed


func test_the_sprayer_cannot_reach_flyers_the_riveter_can() -> void:
	var by_riveter: int = await _flyer_kills_by(BuildingCatalog.GUN)
	var by_sprayer: int = await _flyer_kills_by(BuildingCatalog.FLAME)
	gut.p("flyers killed: Riveter %d, Sprayer %d" % [by_riveter, by_sprayer])
	assert_gt(by_riveter, 3, "the Riveter shoots flyers down")
	assert_eq(by_sprayer, 0, "the Sprayer can't reach the air")


func test_flyers_cross_the_walls_of_an_armed_base() -> void:
	await start_game()
	_tough_core()
	_ring(PixelMaterial.WALL, 1)
	var guns: Array[int] = []
	for offset: Vector2 in [Vector2(16, 0), Vector2(-16, 0), Vector2(0, 16), Vector2(0, -16)]:
		guns.append(place_built(offset, BuildingCatalog.GUN))
	assert_does_not_have(guns, BuildingLayout.NO_BUILDING, "the base fits")
	await run_until(func() -> bool: return buildings.info(guns[3]).ammo > 0.0, 20.0)
	var box: Rect2i = Rect2i(Vector2i(core_at) - Vector2i(34, 34), Vector2i(69, 69))
	var before: int = world.debug_materials(box).count(PixelMaterial.WALL)
	spawn_horde_of(_flyer(), 300, SPAWN)
	await run_for(15.0)
	var after: int = world.debug_materials(box).count(PixelMaterial.WALL)
	gut.p("walled base with 4 Riveters: %d of 300 flyers killed, %d reached the core, wall %d -> %d"
		% [world.horde_killed_total, world.horde_core_total, before, after])
	assert_gt(world.horde_core_total, 0, "flyers got in over the walls")
	assert_gt(world.horde_killed_total, 0, "the guns inside shot some down")
	assert_gt(float(after), before * 0.95, "they flew over the walls, not through them")
