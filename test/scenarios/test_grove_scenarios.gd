extends ScenarioTest
## Forest groves in a fight (issue #4): enemies find their way between the trunks without
## snagging, and a Drill's beam bores the trunks it crosses on its way to an enemy.

## A grove as dense as the Forest's thickest stands (world_generate.glsl tree_at), from the
## arena's top to its bottom so nothing walks round it, this far east of the core (px).
const GROVE_NEAR: int = 28
const GROVE_FAR: int = 72
const TREE_CELL: int = 6
const TREE_CHANCE: float = 0.8
const SPAWN_AT: Vector2 = Vector2(84.0, 0.0)
const CROWD: int = 30
## Enough that the crowd reaching the core doesn't end the run.
const CORE_HP: int = 100000


func _plant_grove() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 5100
	var left: int = int(core_at.x) + GROVE_NEAR
	for cell_y: int in floori(world_px / float(TREE_CELL)):
		for cell_x: int in floori((GROVE_FAR - GROVE_NEAR) / float(TREE_CELL)):
			var at: Vector2 = Vector2(left + (cell_x + rng.randf_range(0.2, 0.8)) * TREE_CELL,
				(cell_y + rng.randf_range(0.2, 0.8)) * TREE_CELL)
			var radius: float = rng.randf_range(0.9, 1.8)
			if rng.randf() >= TREE_CHANCE:
				continue
			for y: int in range(floori(at.y - 2.0), ceili(at.y + 2.0)):
				for x: int in range(floori(at.x - 2.0), ceili(at.x + 2.0)):
					if (Vector2(x, y) + Vector2(0.5, 0.5)).distance_to(at) < radius:
						world.paint(Vector2i(x, y), 0, PixelMaterial.WOOD)


func _count(area: Rect2i, material: int) -> int:
	return world.debug_materials(area).count(material)


func _end_game() -> void:
	main.queue_free()
	main = null
	await get_tree().process_frame
	await get_tree().process_frame


## Living agents but the nests, which are agents too.
func _walkers() -> Array[Vector3]:
	return world.debug_living_agents().filter(func(agent: Vector3) -> bool:
		for at: Vector2 in world.structure_positions.values():
			if at.distance_to(Vector2(agent.x, agent.y)) < 1.0:
				return false
		return true)


## Seconds until every one of a crowd of [param variant] has reached the core, through a grove or
## over open ground. Fails, naming the stragglers, when some never arrive.
func _all_home_in(variant: EnemyVariant, grove: bool) -> float:
	await start_game()
	if grove:
		_plant_grove()
	run_state.core_hp = CORE_HP
	await run_for(1.0) # Let the flow field see the trunks.
	spawn(variant, CROWD, SPAWN_AT)
	await run_for(0.5)
	assert_gt(_walkers().size(), 0, "the crowd is agents, not horde stacks")
	if grove:
		assert_gt(_count(Rect2i(0, 0, world_px, world_px), PixelMaterial.WOOD), 500, "the grove stands")
	var start: float = game_time
	var next_look: float = 0.0
	var left: Array[Vector3] = []
	while game_time - start < 60.0:
		await next_frame()
		if game_time < next_look:
			continue
		next_look = game_time + 0.25
		left = _walkers()
		if left.is_empty():
			break
	var stuck: PackedStringArray = []
	for agent: Vector3 in left:
		stuck.append(str((Vector2(agent.x, agent.y) - core_at).round()))
	assert_eq(left.size(), 0, "nobody is left behind (at %s)" % ", ".join(stuck))
	assert_gt(core_damage, 0, "they reached the core")
	return game_time - start


func _crosses_like_open_ground(size: int) -> void:
	var open: float = await _all_home_in(enemy(EnemyCatalog.MULTIPIXEL, ElementCatalog.NONE, size), false)
	await _end_game()
	var grove: float = await _all_home_in(enemy(EnemyCatalog.MULTIPIXEL, ElementCatalog.NONE, size), true)
	gut.p("%d px agents, last one home: %.1f s over open ground, %.1f s through a grove" % [size, open, grove])
	assert_lt(grove, open * 3.0, "a grove slows them, it doesn't hold them")


func test_small_agents_dont_snag_on_trunks() -> void:
	await _crosses_like_open_ground(1)


func test_big_agents_dont_snag_on_trunks() -> void:
	await _crosses_like_open_ground(5)


func test_the_horde_doesnt_snag_on_trunks() -> void:
	await start_game()
	_plant_grove()
	run_state.core_hp = CORE_HP
	await run_for(1.0)
	spawn_horde(300, SPAWN_AT)
	await run_for(1.0)
	var home: bool = await run_until(func() -> bool: return world.horde_alive == 0, 60.0)
	gut.p("horde left after %.1f s: %d, core damage %d" % [game_time, world.horde_alive, core_damage])
	assert_true(home, "no stack is left between the trunks")


## Trunks don't stop sight, so the Drill aims at an enemy behind them; its beam bores through.
func test_a_drill_bores_trunks_to_reach_an_enemy() -> void:
	await start_game()
	const DRILL_AT: Vector2 = Vector2(14.0, 0.0)
	var trunk: Rect2i = Rect2i(Vector2i(core_at + DRILL_AT) + Vector2i(6, -2), Vector2i(3, 5))
	for y: int in trunk.size.y:
		for x: int in trunk.size.x:
			world.paint(trunk.position + Vector2i(x, y), 0, PixelMaterial.WOOD)
	var target: Vector2 = DRILL_AT + Vector2(13.0, 0.0)
	await spawn_still(enemy(EnemyCatalog.MULTIPIXEL), target, 400)
	assert_gt(place_built(DRILL_AT, BuildingCatalog.RAIL), BuildingLayout.NO_BUILDING, "the Drill stands")
	await run_for(0.5)
	assert_true(await follow_enemy(target), "the enemy is in sight behind the trunk")
	await run_for(15.0)
	var left: int = _count(trunk, PixelMaterial.WOOD)
	var hits: Array[float] = followed_hits()
	gut.p("trunk pixels %d -> %d, hits on the enemy behind it %d" % [trunk.get_area(), left, hits.size()])
	assert_lt(left, trunk.get_area(), "the beam bored the trunk")
	assert_gt(left, 0, "along its line, not the whole trunk")
	assert_gt(hits.size(), 0, "and hits the enemy behind it")
