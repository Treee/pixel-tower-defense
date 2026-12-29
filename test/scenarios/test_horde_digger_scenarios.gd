extends ScenarioTest
## Pixel horde diggers (DESIGN.md "Phase E answers", "Horde layers"): digger stacks spawn in the
## underground layer and tunnel hidden, under rock, walls and buildings alike, out of every turret's
## reach. Near a standing building or the core they surface (rock there breaks) and dig on as ground
## diggers: through the rock in their way, faster the fuller the stack. Plain stacks walk round rock.

## A stone bar across the way from the north, wide enough that walking round is a real detour.
const BAR: Rect2i = Rect2i(-24, -40, 49, 8)
const SPAWN: Vector2 = Vector2(0, -75)
## A stone ring round the core, inside the distance at which diggers come up: they surface in it.
const RING_INNER: float = 15.0
const RING_OUTER: float = 22.0
## A Riveter east of the core, and where hidden diggers start, in its range but far from it.
const TURRET_SPOT: Vector2 = Vector2(18, 8)
const EAST_SPAWN: Vector2 = Vector2(64, 0)


# A bigger arena: diggers start 75 px out.
func before_each() -> void:
	arena = 256


func _tough_core() -> void:
	run_state.core_hp = 100000000


func _bar_rect() -> Rect2i:
	return Rect2i(Vector2i(core_at) + BAR.position, BAR.size)


func _paint_bar() -> void:
	var bar: Rect2i = _bar_rect()
	for y: int in bar.size.y:
		for x: int in bar.size.x:
			world.paint(bar.position + Vector2i(x, y), 0, PixelMaterial.STONE)


func _ring_rect() -> Rect2i:
	var r: int = ceili(RING_OUTER) + 1
	return Rect2i(Vector2i(core_at) - Vector2i(r, r), Vector2i(r, r) * 2)


func _paint_ring() -> void:
	var box: Rect2i = _ring_rect()
	for y: int in range(box.position.y, box.end.y):
		for x: int in range(box.position.x, box.end.x):
			var d: float = (Vector2(x, y) + Vector2(0.5, 0.5)).distance_to(core_at)
			if d >= RING_INNER and d <= RING_OUTER:
				world.paint(Vector2i(x, y), 0, PixelMaterial.STONE)


func _stone_in(area: Rect2i) -> int:
	return world.debug_materials(area).count(PixelMaterial.STONE)


func _digger() -> EnemyVariant:
	return enemy(EnemyCatalog.DIGGER)


func _restart() -> void:
	main.queue_free()
	main = null
	await get_tree().process_frame
	await get_tree().process_frame


func test_hidden_diggers_pass_under_rock_and_surface_near_the_core() -> void:
	await start_game()
	_tough_core()
	_paint_bar()
	await run_for(1.5) # The fields settle round the bar.
	var before: int = _stone_in(_bar_rect())
	spawn_horde_of(_digger(), 160, SPAWN)
	await run_for(2.0)
	var early: Dictionary[String, int] = world.debug_horde()
	gut.p("after 2 s: %d underground, %d on the ground" % [early["under"], early["ground"]])
	assert_gt(early["under"], 140, "diggers start hidden underground")
	assert_eq(early["ground"], 0, "none come up far from the base")
	var reached: bool = await run_until(func() -> bool: return world.horde_core_total > 20, 30.0)
	gut.p("hidden diggers: %d reached the core, bar stone %d -> %d" % [world.horde_core_total, before, _stone_in(_bar_rect())])
	assert_true(reached, "they came up by the core and reached it (%d)" % world.horde_core_total)
	assert_eq(_stone_in(_bar_rect()), before, "they passed under the bar without breaking it")


func test_turrets_cannot_hit_hidden_diggers() -> void:
	await start_game()
	_tough_core()
	var slot: int = place_built(TURRET_SPOT, BuildingCatalog.GUN)
	assert_ne(slot, BuildingLayout.NO_BUILDING, "the turret fits")
	await run_until(func() -> bool: return buildings.info(slot).ammo > 0.0, 20.0)
	spawn_horde_of(_digger(), 160, EAST_SPAWN)
	await run_for(3.0)
	var hidden: Dictionary[String, int] = world.debug_horde()
	var killed_hidden: int = world.horde_killed_total
	gut.p("while hidden: %d killed, %d underground" % [killed_hidden, hidden["under"]])
	assert_eq(killed_hidden, 0, "nothing reaches them underground")
	await run_until(func() -> bool: return world.horde_killed_total > 0, 30.0)
	gut.p("after surfacing: %d killed, %d reached the core" % [world.horde_killed_total, world.horde_core_total])
	assert_gt(world.horde_killed_total, 0, "once up, the Riveter shoots them")


func test_surfacing_diggers_break_out_through_rock() -> void:
	await start_game()
	_tough_core()
	_paint_ring()
	await run_for(1.5)
	var before: int = _stone_in(_ring_rect())
	spawn_horde_of(_digger(), 120, SPAWN)
	var reached: bool = await run_until(func() -> bool: return world.horde_core_total > 0, 40.0)
	var left: int = _stone_in(_ring_rect())
	gut.p("ring: stone %d -> %d, %d reached the core" % [before, left, world.horde_core_total])
	assert_lt(left, before, "they came up in the ring and broke stone")
	assert_true(reached, "and dug through it to the core")


func test_plain_stacks_walk_round_the_rock() -> void:
	await start_game()
	_tough_core()
	_paint_bar()
	await run_for(1.5)
	var before: int = _stone_in(_bar_rect())
	spawn_horde(600, SPAWN)
	await run_for(12.0)
	gut.p("plain: stone %d -> %d, %d reached the core" % [before, _stone_in(_bar_rect()), world.horde_core_total])
	assert_eq(_stone_in(_bar_rect()), before, "plain stacks don't dig")
	assert_gt(world.horde_core_total, 100, "they walked round to the core")


func test_a_fuller_stack_digs_faster() -> void:
	var broken: Array[int] = []
	for count: int in [12, 120]:
		await start_game()
		_tough_core()
		_paint_ring()
		await run_for(1.5)
		var before: int = _stone_in(_ring_rect())
		spawn_horde_of(_digger(), count, Vector2(0, -40))
		await run_for(12.0)
		broken.append(before - _stone_in(_ring_rect()))
		gut.p("%d diggers broke %d stone in 12 s" % [count, broken[-1]])
		await _restart()
	assert_clearly_more(broken[1], broken[0], 2.0, "ten times the diggers dig much faster")



# The bot's home ring (2026-12-22: every surface run lost ~5 core HP a digger in the first digger
# waves, W11-W12, with only 4 guns at home): a dozen supplied Riveters round the core stop a W11
# digger group.
func test_a_dozen_riveters_round_the_core_stop_a_w11_digger_group() -> void:
	await start_game()
	_tough_core()
	var guns: Array[int] = []
	for i: int in 12:
		var slot: int = place_built(Vector2.from_angle(TAU * i / 12.0) * (14.0 + 6.0 * (i % 2)), BuildingCatalog.GUN)
		if slot != BuildingLayout.NO_BUILDING:
			guns.append(slot)
	assert_eq(guns.size(), 12, "the ring fits")
	await run_until(func() -> bool: return buildings.info(guns[guns.size() - 1]).ammo > 0.0, 20.0)
	spawn_horde_of(_digger(), 7, EAST_SPAWN * 1.2, 11)
	await run_for(0.5)
	var gone: bool = await run_until(func() -> bool: return world.debug_horde()["enemies"] == 0, 60.0)
	gut.p("12 Riveters round the core vs 7 level-11 diggers: %d reached the core, %d killed" % [
		world.horde_core_total, world.horde_killed_total])
	assert_true(gone, "the group is dealt with")
	assert_lte(world.horde_core_total, 1, "hardly any reach the core")


# A base away from the core, behind rock: diggers on their way come up at it, not only at the core.
func test_diggers_tunnel_to_an_outpost_and_come_up_there() -> void:
	arena = 352
	await start_game()
	_tough_core()
	var outpost: Vector2 = Vector2(0, -80)
	var guns: Array[int] = []
	for offset: Vector2 in [Vector2(-12, 0), Vector2.ZERO, Vector2(12, 0)]:
		guns.append(place_built(outpost + offset, BuildingCatalog.GUN))
	assert_does_not_have(guns, BuildingLayout.NO_BUILDING, "the outpost fits")
	var bar: Rect2i = Rect2i(Vector2i(core_at) + Vector2i(-40, -125), Vector2i(81, 8))
	for y: int in bar.size.y:
		for x: int in bar.size.x:
			world.paint(bar.position + Vector2i(x, y), 0, PixelMaterial.STONE)
	await run_until(func() -> bool: return buildings.info(guns[2]).ammo > 0.0, 20.0)
	await run_for(1.5)
	var before: int = _stone_in(bar)
	spawn_horde_of(_digger(), 200, Vector2(0, -150))
	var near: Rect2i = Rect2i(Vector2i(core_at + outpost) - Vector2i(30, 22), Vector2i(61, 45))
	var up: int = 0
	for i: int in 80:
		await run_for(0.5)
		up = world.debug_horde(near)["ground"]
		await next_frame()
		if up > 0:
			break
	await run_for(6.0)
	var worn: int = 0
	for slot: int in guns:
		var info: BuildingInfo = buildings.info(slot)
		worn += int(info.hp < info.max_hp)
	gut.p("outpost: %d up near it at first sight, 6 s later %d killed, %d of 3 guns bitten, %d at the core; bar stone %d -> %d"
		% [up, world.horde_killed_total, worn, world.horde_core_total, before, _stone_in(bar)])
	assert_gt(up, 0, "diggers came up at the outpost")
	assert_gt(world.horde_killed_total, 0, "and its guns shot them")
	assert_eq(_stone_in(bar), before, "they passed under the rock in front of it")


# Hidden diggers cost the same passes as walkers plus the bulge drawn over them.
func test_many_hidden_diggers_stay_in_the_gpu_budget() -> void:
	arena = 0 # At scale: the full map.
	await start_game()
	_tough_core()
	world.fog_of_war = false # The bulge is only drawn on ground in sight.
	world.time_passes = true
	# Spread over the whole map, the most ground bulging at once, but far from the core.
	var spots: Array[Vector2] = []
	for x: int in range(-448, 449, 64):
		for y: int in range(-448, 449, 64):
			if Vector2(x, y).length() > 120.0:
				spots.append(Vector2(x, y))
	for hidden: bool in [false, true]:
		for count: int in [20000, 100000]:
			world.kill_all()
			await run_for(0.2)
			for offset: Vector2 in spots:
				if hidden:
					spawn_horde_of(_digger(), int(count / float(spots.size())), offset)
				else:
					spawn_horde(int(count / float(spots.size())), offset)
			await run_for(6.0) # pass_ms averages over about a second.
			var horde_ms: float = world.pass_ms.get("horde", -1.0)
			var census: Dictionary[String, int] = world.debug_horde()
			gut.p("%s %d: %d under, %d on the ground, %d stacks, GPU %.2f ms/tick"
				% ["diggers" if hidden else "walkers", count, census["under"], census["ground"], census["stacks"], horde_ms])
			if hidden:
				assert_gt(float(census["under"]), count * 0.7, "most of the %d are hidden" % count)
			assert_between(horde_ms, 0.0, 3.0, "horde passes under budget")
	look_at(Vector2(200, 0), 100.0)
	await run_for(0.1)
	await snap("bulges")
