extends ScenarioTest
## Pixel horde phase E, element kinds (docs/pixel_horde_plan.md; DESIGN.md "Phase E answers"):
## element Swarm comes as its own horde kind, at most 32 a pixel; kills set off the element's
## death effect by chance (fire ground, EMP), not on every kill; two kinds spawned at one spot
## both come out whole.

const TURRET_SPOT: Vector2 = Vector2(18, 8)
const HORDE_SPOT: Vector2 = Vector2(64, 0)


# A bigger arena: streams start up to 150 px out.
func before_each() -> void:
	arena = 352


func _tough_core() -> void:
	run_state.core_hp = 100000000


func _armed(kind: int, offset: Vector2 = TURRET_SPOT) -> int:
	var slot: int = place_built(offset, kind)
	assert_ne(slot, BuildingLayout.NO_BUILDING, "the turret fits")
	var armed: bool = await run_until(func() -> bool: return buildings.info(slot).ammo > 0.0, 20.0)
	assert_true(armed, "the network brought the turret ammo")
	return slot


func test_element_stacks_hold_at_most_32() -> void:
	await start_game()
	_tough_core()
	spawn_horde(2000, Vector2(0, -150), 1, ElementCatalog.FIRE)
	await run_for(1.5)
	var census: Dictionary[String, int] = world.debug_horde()
	gut.p("fire horde: %d spawned, %d alive in %d stacks, biggest %d"
		% [world.horde_spawned_total, census["enemies"], census["stacks"], census["biggest"]])
	assert_between(world.horde_spawned_total, 1800, 2200, "about 2000 spawned")
	assert_lte(census["biggest"], 32, "no fire stack holds more than 32")
	assert_gt(census["biggest"], 8, "fire stacks still bunch up")


func test_two_kinds_at_one_spot_both_come_out_whole() -> void:
	await start_game()
	_tough_core()
	spawn_horde(600, Vector2(0, -150))
	spawn_horde(300, Vector2(0, -150), 1, ElementCatalog.ACID)
	await run_for(1.0)
	assert_between(world.horde_spawned_total, 820, 980, "plain and acid both spawned (%d of 900)" % world.horde_spawned_total)


func test_fire_kills_light_some_ground_not_all() -> void:
	await start_game()
	_tough_core()
	await _armed(BuildingCatalog.PULSE)
	await _armed(BuildingCatalog.GUN, Vector2(18, -8))
	spawn_horde(600, HORDE_SPOT, 1, ElementCatalog.FIRE)
	var area: Rect2i = Rect2i(Vector2i(core_at) + Vector2i(-10, -40), Vector2i(90, 80))
	var most_fire: int = 0
	for i: int in 16:
		await run_for(0.5)
		var materials: PackedByteArray = world.debug_materials(area)
		await next_frame()
		most_fire = maxi(most_fire, materials.count(PixelMaterial.FIRE))
	var killed: int = world.horde_killed_total
	# One burst covers about 40 pixels; a burst on every kill would cover killed * 40.
	gut.p("fire horde: %d killed, most burning pixels at once %d" % [killed, most_fire])
	assert_gt(killed, 50, "the turrets killed fire enemies")
	assert_gt(most_fire, 0, "some fire kills left burning ground")
	assert_lt(most_fire, killed * 40 / 3, "far from every kill burst into fire")


func test_electric_kills_set_off_emps() -> void:
	await start_game()
	_tough_core()
	var slot: int = await _armed(BuildingCatalog.GUN)
	spawn_horde(400, HORDE_SPOT, 1, ElementCatalog.ELECTRIC)
	var darkened: bool = await run_until(func() -> bool: return buildings.is_dark(slot), 20.0)
	gut.p("electric horde: %d killed" % world.horde_killed_total)
	assert_true(darkened, "an electric kill near the gun knocked it out")


# An EMP darkens a building for 1.5 s, then it shrugs EMPs off for 5 s, so even a steady electric
# stream through a base may only keep a gun dark for about a quarter of the fight.
func test_an_electric_stream_does_not_stun_lock_a_base() -> void:
	await start_game()
	_tough_core()
	var guns: Array[int] = []
	for x: int in [18, 30, 42, 54]:
		for y: int in [-8, 8]:
			guns.append(await _armed(BuildingCatalog.GUN, Vector2(x, y)))
	var dark_frames: Dictionary[int, int] = {}
	var dark_run: Dictionary[int, int] = {}
	var longest: int = 0
	var frames: int = 0
	var half_dark: int = 0
	var all_dark: int = 0
	for step: int in 40:
		spawn_horde(60, Vector2(110, 0), 1, ElementCatalog.ELECTRIC)
		for i: int in 30:
			await next_frame()
			frames += 1
			var dark: int = 0
			for slot: int in guns:
				if buildings.is_dark(slot):
					dark += 1
					dark_frames[slot] = dark_frames.get(slot, 0) + 1
					dark_run[slot] = dark_run.get(slot, 0) + 1
					longest = maxi(longest, dark_run[slot])
				else:
					dark_run[slot] = 0
			half_dark += int(dark * 2 >= guns.size())
			all_dark += int(dark == guns.size())
	var worst: float = 0.0
	var total: int = 0
	for slot: int in dark_frames:
		worst = maxf(worst, dark_frames[slot] / float(frames))
		total += dark_frames[slot]
	gut.p("electric stream, 20 s on 8 Riveters: %d spawned, %d killed, %d at the core; dark on average %.0f%%, worst gun %.0f%%, longest %.1f s; half the base dark %.0f%% of the time, all of it %.0f%%"
		% [world.horde_spawned_total, world.horde_killed_total, world.horde_core_total,
			100.0 * total / (frames * guns.size()), 100.0 * worst, longest / 60.0,
			100.0 * half_dark / frames, 100.0 * all_dark / frames])
	assert_gt(total, 0, "EMPs went off in the base")
	assert_lt(worst, 0.4, "no gun is dark for most of the fight")
	assert_lt(longest / 60.0, 3.0, "EMPs don't chain on one gun")
