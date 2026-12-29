extends ScenarioTest
## The pixel horde (docs/pixel_horde_plan.md). Phase A: stacks flow down the flow field to the
## core without losing or doubling anyone, press on and bite buildings in their way, and stay
## cheap on the GPU at 1024² with many alive. Phase B: every turret kind kills stacks, kills are
## counted (spawned = alive + reached the core + killed), one blast kills several. Phase C:
## statuses and pushes on the ground: frozen stacks hold still, a shockwave opens a hole in a
## stream that refills, elemental shots leave their status where they land, the Sprayer wets and
## pushes, the Charge stamps a shockwave.

## GPU budget for the horde's passes at 200k alive (1024²), ms per tick.
const HORDE_BUDGET_MS: float = 3.0
## Phase B: a turret beside the lane east of the core, and where the horde starts (it streams
## west past the turret to the core).
const TURRET_SPOT: Vector2 = Vector2(18, 8)
const HORDE_SPOT: Vector2 = Vector2(64, 0)
const TURRET_NAMES: Dictionary[int, String] = {
	BuildingCatalog.GUN: "Riveter", BuildingCatalog.RAIL: "Drill", BuildingCatalog.MORTAR: "Charge",
	BuildingCatalog.PULSE: "Emitter", BuildingCatalog.FLAME: "Sprayer",
}


# A bigger arena: streams start up to 150 px out.
func before_each() -> void:
	arena = 352


# The core can't fall during these tests (the horde does damage, it is not what's measured).
func _tough_core() -> void:
	run_state.core_hp = 100000000


func test_horde_reaches_the_core_and_nobody_is_lost() -> void:
	await start_game()
	_tough_core()
	world.spawn_horde(core_at + Vector2(0, -120), 3000)
	await run_for(1.0)
	var spawned: int = world.horde_spawned_total
	assert_between(spawned, 2700, 3300, "about 3000 spawned")
	var reached: bool = await run_until(func() -> bool: return world.horde_core_total > 0, 20.0)
	assert_true(reached, "the horde reached the core")
	await run_for(2.0)
	# The counters run a tick or two behind the cells, so read both after the spawn settles.
	var census: Dictionary[String, int] = world.debug_horde()
	await next_frame()
	var balance: int = census["enemies"] + world.horde_core_total
	assert_almost_eq(balance, world.horde_spawned_total, 300, "spawned = alive + reached the core (%d alive, %d core, %d spawned)"
		% [census["enemies"], world.horde_core_total, world.horde_spawned_total])
	assert_gt(core_damage, 0, "the core took damage from the horde")
	assert_lt(census["biggest"], 256, "no stack holds more than the cap")


func test_horde_bites_a_building_in_its_way() -> void:
	await start_game()
	_tough_core()
	# The core sealed in a wall ring whose only gate is one transmitter, north: the horde must
	# press on it (with a way round, the flow field leads round the building).
	var gate: int = place_built(Vector2(0, -30), BuildingCatalog.TRANSMITTER)
	var slots: Array[int] = [gate]
	for i: int in 720:
		var spot: Vector2 = Vector2.from_angle(TAU * i / 720.0) * 30.0
		if absf(spot.x) > 4.0 or spot.y > 0.0:
			world.paint(Vector2i(core_at + spot), 1, PixelMaterial.WALL)
	await run_for(0.5)
	world.spawn_horde(core_at + Vector2(0, -90), 6000)
	await run_for(8.0)
	var bitten: int = 0
	for slot: int in slots:
		var info: BuildingInfo = buildings.info(slot)
		if info.hp < info.max_hp:
			bitten += 1
	assert_gt(bitten, 0, "the horde bit the buildings in its way")


func test_horde_perf_at_scale() -> void:
	arena = 0 # At scale: the full map.
	await start_game()
	_tough_core()
	world.time_passes = true
	for count: int in [20000, 200000]:
		world.kill_all()
		await run_for(0.2)
		# Spread over eight spots far from the core, so the crowd is still on its way.
		for i: int in 8:
			world.spawn_horde(core_at + Vector2.from_angle(TAU * i / 8.0) * 380.0, int(count / 8.0))
		await run_for(3.0)
		var stats: FrameStats = await measure(3.0)
		var horde_ms: float = world.pass_ms.get("horde", -1.0)
		gut.p("horde %d spawned, %d alive: GPU %.2f ms/tick; CPU frame median %.2f ms"
			% [world.horde_spawned_total, world.horde_alive, horde_ms, stats.median_ms(FrameStats.FRAME)])
		assert_gt(world.horde_alive, count * 0.8, "most of the %d are alive" % count)
		assert_between(horde_ms, 0.0, HORDE_BUDGET_MS, "horde passes under budget at %d" % count)


# A finished turret of [param kind] at [param offset] with ammo in it (through the network).
func _armed(kind: int, offset: Vector2 = TURRET_SPOT) -> int:
	var slot: int = place_built(offset, kind)
	assert_ne(slot, BuildingLayout.NO_BUILDING, "the %s fits" % TURRET_NAMES[kind])
	var armed: bool = await run_until(func() -> bool: return buildings.info(slot).ammo > 0.0, 20.0)
	assert_true(armed, "the network brought the %s ammo" % TURRET_NAMES[kind])
	return slot


# Spawned = alive + reached the core + killed, read after things settle (the counters run a tick
# or two behind the cells).
func _assert_conserved(margin: int) -> void:
	await run_for(0.5)
	var census: Dictionary[String, int] = world.debug_horde()
	await next_frame()
	var balance: int = census["enemies"] + world.horde_core_total + world.horde_killed_total
	assert_almost_eq(balance, world.horde_spawned_total, margin,
		"spawned = alive + core + killed (%d alive, %d core, %d killed, %d spawned)"
		% [census["enemies"], world.horde_core_total, world.horde_killed_total, world.horde_spawned_total])


func test_every_turret_kind_kills_horde_stacks() -> void:
	for kind: int in TURRET_NAMES:
		await start_game()
		_tough_core()
		var slot: int = await _armed(kind)
		world.spawn_horde(core_at + HORDE_SPOT, 400)
		await run_until(func() -> bool: return world.horde_killed_total >= 20, 20.0)
		var info: BuildingInfo = buildings.info(slot)
		gut.p("%s: %d killed, %d reached the core, %d kills counted by the game, XP %.1f"
			% [TURRET_NAMES[kind], world.horde_killed_total, world.horde_core_total, kills, info.xp])
		assert_gte(world.horde_killed_total, 20, "the %s killed horde enemies" % TURRET_NAMES[kind])
		assert_gt(kills, 0, "the game's kill count includes horde kills (%s)" % TURRET_NAMES[kind])
		assert_gt(info.xp, 0.0, "the %s earned XP on the horde" % TURRET_NAMES[kind])
		await _assert_conserved(40)
		main.queue_free()
		main = null
		await get_tree().process_frame
		await get_tree().process_frame


func test_horde_kills_drop_rubble_and_nobody_is_lost() -> void:
	await start_game()
	_tough_core()
	await _armed(BuildingCatalog.GUN)
	await _armed(BuildingCatalog.PULSE, Vector2(18, -8))
	world.spawn_horde(core_at + HORDE_SPOT, 1500)
	await run_for(15.0)
	assert_gt(world.horde_killed_total, 100, "the turrets killed many (%d)" % world.horde_killed_total)
	var lying: int = world.debug_debris_totals()["units"]
	assert_gt(lying, 0, "horde kills dropped rubble piles (%d units on the ground)" % lying)
	await _assert_conserved(60)


func test_one_blast_kills_several_horde_enemies() -> void:
	await start_game()
	_tough_core()
	await _armed(BuildingCatalog.MORTAR)
	world.spawn_horde(core_at + HORDE_SPOT, 3000)
	await run_until(func() -> bool: return world.horde_killed_total >= 50, 20.0)
	var most: int = 0
	for killed: int in kill_ticks:
		most = maxi(most, killed)
	gut.p("Charge: %d killed, most in one tick %d" % [world.horde_killed_total, most])
	assert_gte(most, 5, "one Charge blast killed several enemies at once (most in a tick: %d)" % most)


# --- Phase C: statuses and pushes on the ground -------------------------------------------------

# A square of side 2 * [param half] + 1 round world pixel [param at].
static func _box(at: Vector2, half: int) -> Rect2i:
	return Rect2i(Vector2i(at) - Vector2i(half, half), Vector2i(half, half) * 2 + Vector2i.ONE)


func test_frozen_horde_holds_still_then_walks_on() -> void:
	await start_game()
	_tough_core()
	var at: Vector2 = core_at + Vector2(0, -120)
	world.spawn_horde(at, 1500)
	await run_for(0.3)
	var box: Rect2i = _box(at, 12)
	world.debug_set_horde_status(box, StatusCatalog.FROZEN, 2.0)
	await run_for(0.2)
	var before: int = world.debug_horde(box)["enemies"]
	await run_for(1.5)
	var frozen: int = world.debug_horde(box)["enemies"]
	await run_for(4.0)
	var thawed: int = world.debug_horde(box)["enemies"]
	gut.p("in the frozen box: %d, after 1.5 s frozen %d, after the thaw %d" % [before, frozen, thawed])
	assert_gt(before, 1000, "the horde stood in the box when it froze")
	assert_almost_eq(frozen, before, int(before * 0.03) + 5, "frozen stacks held still")
	assert_lt(thawed, before / 2.0, "after the thaw the horde walked on")
	var statuses: Dictionary[String, int] = world.debug_horde_status(box)
	assert_eq(statuses["frozen"], 0, "the frost wore off")


# Spawns a steady stream at [param source] for [param seconds] (a spawn every 0.1 s).
func _stream_for(source: Vector2, seconds: float) -> void:
	var left: float = seconds
	while left > 0.0:
		world.spawn_horde(source, 150)
		await run_for(0.1)
		left -= 0.1


func test_a_shockwave_opens_a_hole_that_refills() -> void:
	await start_game()
	_tough_core()
	var source: Vector2 = core_at + Vector2(0, -150)
	var point: Vector2 = core_at + Vector2(0, -115)
	var hole: Rect2i = _box(point, 3)
	await _stream_for(source, 6.0)
	var before: int = world.debug_horde(hole)["enemies"]
	world.debug_horde_shock(Vector2i(point), 9)
	await _stream_for(source, 0.2)
	var during: int = world.debug_horde(hole)["enemies"]
	await _stream_for(source, 2.5)
	var after: int = world.debug_horde(hole)["enemies"]
	gut.p("enemies at the blast point: before %d, during the shockwave %d, 2.5 s later %d" % [before, during, after])
	assert_gt(before, 100, "the stream runs thick through the point")
	assert_lt(during, before / 4.0, "the shockwave emptied the point")
	assert_gt(after, before / 2.0, "the stream filled the hole again")


# What a turret of [param kind] with [param element] shots leaves on the horde's ground, read
# until [param key] (a debug_horde_status key) shows up or 15 s pass.
func _leaves_on_horde(kind: int, element: int, key: String) -> bool:
	await start_game()
	_tough_core()
	var slot: int = await _armed(kind)
	if element != ElementCatalog.NONE:
		world.set_turret_element(slot, element)
		world.add_element_shots(slot, 100000.0)
	var area: Rect2i = Rect2i(Vector2i(core_at) + Vector2i(-10, -50), Vector2i(110, 100))
	world.spawn_horde(core_at + HORDE_SPOT, 1500)
	var seen: bool = await run_until(func() -> bool: return world.debug_horde_status(area)[key] > 0, 15.0)
	gut.p("%s with element %d: %s %s, %d killed" % [TURRET_NAMES[kind], element, key, "seen" if seen else "never seen",
		world.horde_killed_total])
	main.queue_free()
	main = null
	await get_tree().process_frame
	await get_tree().process_frame
	return seen


func test_shots_leave_statuses_and_pushes_on_horde_ground() -> void:
	assert_true(await _leaves_on_horde(BuildingCatalog.GUN, ElementCatalog.FROST, "chilled"),
		"frost bullets chill the ground under the stacks they hit")
	assert_true(await _leaves_on_horde(BuildingCatalog.PULSE, ElementCatalog.ACID, "corroded"),
		"an acid Emitter corrodes the ground under the stacks in its ring")
	assert_true(await _leaves_on_horde(BuildingCatalog.FLAME, ElementCatalog.NONE, "wet"),
		"the Sprayer wets the ground under the stacks in its cone")
	assert_true(await _leaves_on_horde(BuildingCatalog.FLAME, ElementCatalog.NONE, "pushed"),
		"the Sprayer pushes the stacks in its cone")
	assert_true(await _leaves_on_horde(BuildingCatalog.MORTAR, ElementCatalog.NONE, "shock"),
		"the Charge's blast stamps a shockwave")


# --- Phase D: the swarm comes as the horde -------------------------------------------------

# Waits for a placed nest with a path to the core (nest_director places them at the start);
# its structure slot, or -1.
func _open_nest() -> int:
	var found: Array[int] = [-1]
	await run_until(func() -> bool:
		for slot: int in world.structure_positions:
			if slot < GpuWorld.NEST_SLOTS and world.open_structures & (1 << slot) != 0:
				found[0] = slot
				return true
		return false, 15.0)
	return found[0]


# Horde enemies within [param radius] of [param at].
func _horde_near(at: Vector2, radius: int) -> int:
	return world.debug_horde(Rect2i(Vector2i(at) - Vector2i(radius, radius), Vector2i(radius, radius) * 2))["enemies"]


func test_a_waves_swarm_pours_out_of_its_nest_as_horde() -> void:
	await start_game()
	_tough_core()
	var nest: int = await _open_nest()
	assert_gt(nest, -1, "a nest stands with a path to the core")
	if nest < 0:
		return
	var swarm: EnemyVariant = EnemyVariant.new(EnemyCatalog.SWARM)
	var big: EnemyVariant = EnemyVariant.new(EnemyCatalog.MULTIPIXEL)
	world.set_variants([swarm, big] as Array[EnemyVariant], 1.0, 1)
	world.set_spawn_sites(PackedFloat32Array([0.0]), PackedInt32Array([nest]))
	await run_for(0.3)
	var agents_before: int = world.agents_alive()
	world.queue_spawns([400, 4] as Array[int])
	await run_for(0.3)
	var at: Vector2 = world.structure_positions[nest]
	var near: int = _horde_near(at, 24)
	await next_frame()
	gut.p("nest %d at %s: %d spawned into the horde, %d near the nest, agents %d -> %d"
		% [nest, at, world.horde_spawned_total, near, agents_before, world.agents_alive()])
	assert_between(world.horde_spawned_total, 340, 460, "about 400 Swarm came as horde stacks")
	assert_gt(near, 300, "round the nest")
	assert_eq(world.agents_alive() - agents_before, 4, "the 4 multipixels came as agents")


func test_horde_swarm_counts_as_alive_for_the_waves() -> void:
	await start_game()
	_tough_core()
	spawn_horde(600, Vector2(0, -150))
	await run_for(0.5)
	assert_gt(world.horde_alive, 500, "the stacks are out")
	assert_gt(waves.alive(), 500, "the wave director counts them (%d)" % waves.alive())


func test_a_dens_swarm_pours_out_round_it_as_horde() -> void:
	await start_game(false, false, func(game: Main) -> void:
		var dens: DenDirector = game.get_node("DenDirector") as DenDirector
		dens.min_dens = 1
		dens.max_dens = 1)
	_tough_core()
	var placed: bool = await run_until(func() -> bool: return world.structure_positions.has(GpuWorld.NEST_SLOTS), 15.0)
	assert_true(placed, "the den stands")
	if not placed:
		return
	var at: Vector2 = world.structure_positions[GpuWorld.NEST_SLOTS]
	# Its pocket opened (as if dug into), so the horde can pour out.
	world.open_structures |= 1 << GpuWorld.NEST_SLOTS
	var swarm: EnemyVariant = EnemyVariant.new(EnemyCatalog.SWARM)
	world.set_den_horde(0, [swarm] as Array[EnemyVariant], 1.0, 0)
	world.queue_den_spawns(0, [300] as Array[int])
	await run_for(0.3)
	var near: int = _horde_near(at, 24)
	await next_frame()
	gut.p("den at %s: %d spawned, %d near it" % [at, world.horde_spawned_total, near])
	assert_between(world.horde_spawned_total, 250, 350, "about 300 came as horde stacks")
	assert_gt(near, 200, "round the den")


# How much of a 400 pack gets past Riveters beside its lane: a Riveter is a single-target gun, one
# kills only about 30 of them on the way past and each further one adds about as many.
func test_more_riveters_kill_more_of_a_pack() -> void:
	var killed: Array[int] = []
	for count: int in [1, 2, 4]:
		await start_game()
		_tough_core()
		for offset: Vector2 in [TURRET_SPOT, Vector2(18, -8), Vector2(30, 8), Vector2(30, -8)].slice(0, count):
			await _armed(BuildingCatalog.GUN, offset)
		spawn_horde(400, HORDE_SPOT)
		await run_for(1.0)
		await run_until(func() -> bool: return world.horde_alive == 0, 40.0)
		killed.append(world.horde_killed_total)
		gut.p("%d Riveters vs %d swarm: %d killed, %d reached the core, %d still alive"
			% [count, world.horde_spawned_total, world.horde_killed_total, world.horde_core_total, world.horde_alive])
		main.queue_free()
		main = null
		await get_tree().process_frame
		await get_tree().process_frame
	assert_clearly_more(killed[2], killed[0], 2.0, "four Riveters kill far more than one")
