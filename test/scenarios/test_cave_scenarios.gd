extends ScenarioTest
## The cave world's rock rules in play (DESIGN.md "Enemies and rock in the closed world"): flyers
## find their way through the tunnels, bosses crush walls but not rock, and a burrow whose pocket
## is barely dug open pours out its wave there and nowhere else.

const RING_RADIUS: float = 34.0
const BOSS_SPOT: Vector2 = Vector2(0, -60)
## The first nest takes the pocket just past the shell.
const FIRST_NEST: int = 0


func _tough_core() -> void:
	run_state.core_hp = 100000000


# Digs a passage from [param from] to [param to] (world px), [param brush] the paint radius.
func _dig(from: Vector2, to: Vector2, brush: int) -> void:
	var steps: int = ceili(from.distance_to(to))
	for i: int in steps + 1:
		world.paint(Vector2i(from.lerp(to, i / float(steps))), brush, PixelMaterial.EMPTY)


# A closed ring of [param material] round the core.
func _ring(material: int) -> void:
	for i: int in 720:
		world.paint(Vector2i(core_at + Vector2.from_angle(TAU * i / 720.0) * RING_RADIUS), 3, material)


func _count_of(material: int) -> int:
	return world.debug_materials(Rect2i(0, 0, world_px, world_px)).count(material)


# Living agents of [param kind] standing inside natural rock.
func _agents_in_rock(kind: int) -> int:
	var ground: PackedByteArray = world.debug_materials(Rect2i(0, 0, world_px, world_px))
	var inside: int = 0
	for agent: Vector3 in world.debug_living_agents(1000):
		if int(agent.z) == kind and ground[int(agent.y) * world_px + int(agent.x)] \
				in [PixelMaterial.STONE, PixelMaterial.ORE, PixelMaterial.BEDROCK]:
			inside += 1
	return inside


func test_flyers_follow_the_tunnels_to_the_core() -> void:
	await start_cave_game()
	_tough_core()
	# The cavern nearest the core gets a passage through the shell; the flock starts in a cavern
	# joined to it, so its only way in is the tunnel between the two.
	var layout: CaveLayout = world.cave_layout
	var near: int = 0
	for i: int in layout.caverns.size():
		if layout.caverns[i].a.distance_to(core_at) < layout.caverns[near].a.distance_to(core_at):
			near = i
	var far: int = -1
	for link: Vector2i in layout.links:
		if link.x == near or link.y == near:
			var other: int = link.y if link.x == near else link.x
			if far < 0 or layout.caverns[other].a.distance_to(layout.caverns[near].a) \
					< layout.caverns[far].a.distance_to(layout.caverns[near].a):
				far = other
	assert_gt(far, -1, "a tunnel leads on from the nearest cavern")
	if far < 0:
		return
	var start: Vector2 = layout.caverns[far].a - core_at
	_dig(core_at, layout.caverns[near].a, 5)
	await run_for(3.0) # The flyers' field spreads through the tunnels.
	look_at(start * 0.5, start.length())
	spawn_horde_of(enemy(EnemyCatalog.FLYER), 200, start)
	# A fire flyer isn't a horde kind: these fly as agents, with their own steering.
	spawn(enemy(EnemyCatalog.FLYER, ElementCatalog.FIRE), 20, start)
	await run_for(2.0)
	var agents: int = world.agents_alive()
	var in_rock: int = 0
	var started: float = game_time
	while game_time - started < 60.0 and (world.horde_core_total < 150 or world.agents_alive() > agents * 0.25):
		await run_for(2.0)
		in_rock += _agents_in_rock(EnemyCatalog.FLYER)
	gut.p("from %.0f px out: %d of %d horde flyers in, agents %d -> %d, %.0f s, %d seen in rock"
		% [start.length(), world.horde_core_total, world.horde_spawned_total, agents, world.agents_alive(),
			game_time - started, in_rock])
	assert_gt(agents, 0, "agent flyers came")
	assert_gt(world.horde_core_total, 100, "most of the flock came through the tunnel")
	assert_lt(float(world.agents_alive()), agents * 0.5, "most agent flyers did too")
	assert_eq(in_rock, 0, "none flew through rock")


# A W10 boss against a closed ring of [param material]: [reached the core, ring pixels before, after].
func _boss_against(material: int) -> Array[int]:
	await start_game()
	_tough_core()
	_ring(material)
	await run_for(1.0)
	var before: int = _count_of(material)
	var boss: EnemyVariant = waves.boss_for(10, RandomNumberGenerator.new())
	boss.element = ElementCatalog.NONE
	boss.fixed_speed = 12.0 # Three times its pace, to keep the test short.
	var ends: Array[bool] = []
	world.boss_ended.connect(func(_slot: int, reached_core: bool, _hp: float) -> void: ends.append(reached_core))
	spawn(boss, 1, BOSS_SPOT, 10)
	await run_until(func() -> bool: return not ends.is_empty(), 20.0)
	var reached: int = 1 if ends.has(true) else 0
	var after: int = _count_of(material)
	gut.p("boss against %s: reached the core %d, ring %d -> %d px, at %s"
		% ["walls" if material == PixelMaterial.WALL else "rock", reached, before, after,
			world.debug_living_agents(100).filter(func(a: Vector3) -> bool: return Vector2(a.x, a.y).distance_to(core_at) < 60.0)])
	if material == PixelMaterial.STONE:
		assert_true(world.wave_boss_alive(), "the boss is still out there")
	main.queue_free()
	main = null
	await get_tree().process_frame
	await get_tree().process_frame
	return [reached, before, after]


func test_rock_stops_a_boss_that_walls_do_not() -> void:
	var walls: Array[int] = await _boss_against(PixelMaterial.WALL)
	var rock: Array[int] = await _boss_against(PixelMaterial.STONE)
	assert_eq(walls[0], 1, "it broke through the wall ring")
	assert_lt(walls[2], walls[1], "crushing walls on its way")
	assert_eq(rock[0], 0, "the rock ring held it")
	assert_eq(rock[2], rock[1], "without losing a pixel")


func test_a_barely_open_pocket_pours_its_wave_out_there() -> void:
	await start_cave_game()
	_tough_core()
	await run_until(func() -> bool: return world.structure_positions.has(FIRST_NEST), 10.0)
	assert_true(world.structure_positions.has(FIRST_NEST), "the first burrow stands")
	if not world.structure_positions.has(FIRST_NEST):
		return
	var at: Vector2 = world.structure_positions[FIRST_NEST]
	var bit: int = 1 << FIRST_NEST
	look_at((at - core_at) * 0.5, at.distance_to(core_at))
	await run_for(2.0)
	assert_eq(world.open_structures & bit, 0, "sealed, it sleeps")
	# Dug wider a pixel each way until a path leads out: the narrowest passage that wakes it.
	var brush: int = -1
	while brush < 5 and world.open_structures & bit == 0:
		brush += 1
		_dig(at, core_at, brush)
		await run_for(3.0)
	gut.p("pocket at %.0f px opened by a passage %d px wide" % [at.distance_to(core_at), brush * 2 + 1])
	assert_ne(world.open_structures & bit, 0, "the passage opened the pocket")
	await snap("open")
	var agents_before: int = world.agents_alive()
	world.set_variants([enemy(EnemyCatalog.SWARM), enemy(EnemyCatalog.MULTIPIXEL)] as Array[EnemyVariant], 1.0, 1)
	world.set_spawn_sites(PackedFloat32Array([0.0]), PackedInt32Array([FIRST_NEST]))
	await run_for(0.3)
	world.queue_spawns([400, 10] as Array[int])
	await run_for(0.3)
	var reach: int = roundi(world.terrain.pocket_radius + CaveLayout.POCKET_ROUGH) + 4
	var pocket: Rect2i = Rect2i(Vector2i(at) - Vector2i(reach, reach), Vector2i(reach, reach) * 2)
	var near: int = world.debug_horde(pocket)["enemies"]
	var everywhere: int = world.debug_horde()["enemies"]
	var agents: int = world.agents_alive() - agents_before
	gut.p("%d horde spawned, %d of %d in the pocket, %d agents, %d of them in rock" % [world.horde_spawned_total,
		near, everywhere, agents, _agents_in_rock(EnemyCatalog.MULTIPIXEL)])
	assert_gt(world.horde_spawned_total, 300, "the whole swarm came")
	assert_eq(near, everywhere, "all of it inside the pocket")
	assert_eq(agents, 10, "and every multipixel")
	assert_eq(_agents_in_rock(EnemyCatalog.MULTIPIXEL), 0, "none inside rock")
	var spawned: int = world.horde_spawned_total
	await run_until(func() -> bool:
		return world.horde_core_total > spawned * 0.8 and world.agents_alive() <= agents_before + 2, 90.0)
	gut.p("%d of %d swarm got out to the core, %d multipixels left"
		% [world.horde_core_total, spawned, world.agents_alive() - agents_before])
	assert_gt(float(world.horde_core_total), spawned * 0.5, "the swarm squeezes out to the core")
	assert_lt(world.agents_alive() - agents_before, 5, "and most multipixels")
