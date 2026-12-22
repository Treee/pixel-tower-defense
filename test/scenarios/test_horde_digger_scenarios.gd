extends ScenarioTest
## Pixel horde phase E, diggers (DESIGN.md "Phase E answers"): digger stacks head roughly straight
## for the core and dig through rock in their way even when there is a way round; plain stacks walk
## round; a fuller stack digs faster.

## A stone bar across the way from the north, wide enough that walking round is a real detour.
const BAR: Rect2i = Rect2i(-24, -40, 49, 8)
const SPAWN: Vector2 = Vector2(0, -75)


func _tough_core() -> void:
	run_state.core_hp = 100000000


func _bar_rect() -> Rect2i:
	return Rect2i(Vector2i(core_at) + BAR.position, BAR.size)


func _paint_bar() -> void:
	var bar: Rect2i = _bar_rect()
	for y: int in bar.size.y:
		for x: int in bar.size.x:
			world.paint(bar.position + Vector2i(x, y), 0, PixelMaterial.STONE)


func _stone_left() -> int:
	var materials: PackedByteArray = world.debug_materials(_bar_rect())
	return materials.count(PixelMaterial.STONE)


func _digger() -> EnemyVariant:
	return enemy(EnemyCatalog.DIGGER)


func test_diggers_dig_through_rock_instead_of_walking_round() -> void:
	await start_game()
	_tough_core()
	_paint_bar()
	await run_for(1.5) # The fields settle round the bar.
	var before: int = _stone_left()
	spawn_horde_of(_digger(), 160, SPAWN)
	await run_for(12.0)
	var left: int = _stone_left()
	var wear: float = world.debug_rock_wear(_bar_rect())
	gut.p("diggers: stone %d -> %d, wear left %.1f HP, %d reached the core" % [before, left, wear, world.horde_core_total])
	assert_lt(left, before - 8, "the diggers broke stone out of the bar (%d -> %d)" % [before, left])


func test_plain_stacks_walk_round_the_rock() -> void:
	await start_game()
	_tough_core()
	_paint_bar()
	await run_for(1.5)
	var before: int = _stone_left()
	spawn_horde(600, SPAWN)
	await run_for(12.0)
	gut.p("plain: stone %d -> %d, %d reached the core" % [before, _stone_left(), world.horde_core_total])
	assert_eq(_stone_left(), before, "plain stacks don't dig")
	assert_gt(world.horde_core_total, 100, "they walked round to the core")


func test_a_fuller_stack_digs_faster() -> void:
	var broken: Array[int] = []
	for count: int in [12, 120]:
		await start_game()
		_tough_core()
		_paint_bar()
		await run_for(1.5)
		var before: int = _stone_left()
		spawn_horde_of(_digger(), count, SPAWN)
		await run_for(8.0)
		broken.append(before - _stone_left())
		gut.p("%d diggers broke %d stone in 8 s" % [count, broken[-1]])
		main.queue_free()
		main = null
		await get_tree().process_frame
		await get_tree().process_frame
	assert_gt(broken[1], broken[0] * 2, "ten times the diggers dig much faster (%s)" % str(broken))
