extends ScenarioTest
## Performance at scale: CPU cost per part (FrameCosts) of a big built network, measured in
## the real game. Budgets are per frame, in ms, on the dev machine (RTX 2080); a failing budget
## names the part that went over and prints the whole table.

## Transmitters on a grid this far apart (link range 24), out to GRID_RADIUS from the core.
const GRID_STEP: float = 20.0
const GRID_RADIUS: float = 190.0
## Where the other buildings go around each transmitter.
const AROUND: Array[Vector2] = [Vector2(7, 7), Vector2(-7, 7), Vector2(7, -7), Vector2(-7, -7), Vector2(10, 0), Vector2(0, 10)]
const TURRETS: Array[int] = [BuildingCatalog.GUN, BuildingCatalog.RAIL, BuildingCatalog.MORTAR, BuildingCatalog.PULSE]
## About the big runs' mix (run 17, bot runs): ~250 relays, ~50 generators, the rest turrets.
const TARGET_BUILDINGS: int = 720
const GENERATOR_EVERY: int = 9

## Budget for the CPU side of the buildings (requests + dispatch + packets), per frame. A 60 fps
## frame is 16.7 ms for everything.
const BUILDINGS_BUDGET_MS: float = 8.0


## Spokes: single transmitter chains out from the core, like the bot builds them (few links,
## so they fill up under load).
const SPOKES: int = 16


# Transmitter spots on a grid out to GRID_RADIUS: a dense mesh with many ways round.
static func _grid_spots() -> Array[Vector2]:
	var spots: Array[Vector2] = []
	var cells: int = ceili(GRID_RADIUS / GRID_STEP)
	for y: int in range(-cells, cells + 1):
		for x: int in range(-cells, cells + 1):
			var offset: Vector2 = Vector2(x, y) * GRID_STEP
			if offset.length() <= GRID_RADIUS and offset.length() > 12.0:
				spots.append(offset)
	return spots


# Transmitter spots along SPOKES straight chains, GRID_STEP apart.
static func _spoke_spots() -> Array[Vector2]:
	var spots: Array[Vector2] = []
	for i: int in SPOKES:
		var dir: Vector2 = Vector2.from_angle(TAU * i / SPOKES)
		var along: float = 16.0
		while along <= GRID_RADIUS + 30.0:
			spots.append(dir * along)
			along += GRID_STEP
	return spots


# A bigger arena: networks at scale reach 220 px out: the full map.
func before_each() -> void:
	arena = 0


# A network like a late run's: transmitters at [param spots] (built nearest the core first, so
# each links to one already standing), turrets and generators round them; all built, every
# turret empty and asking for ammo. Returns how many buildings stand.
func _big_network(spots: Array[Vector2]) -> int:
	spots.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.length() < b.length())
	for spot: Vector2 in spots:
		place_built(spot, BuildingCatalog.TRANSMITTER)
	var count: int = buildings.layout.slots().size()
	var turn: int = 0
	for spot: Vector2 in spots:
		for around: Vector2 in AROUND:
			if count >= TARGET_BUILDINGS:
				return count
			var kind: int = BuildingCatalog.GENERATOR if turn % GENERATOR_EVERY == 0 else TURRETS[turn % TURRETS.size()]
			if place_built(spot + around, kind) != BuildingLayout.NO_BUILDING:
				count += 1
				turn += 1
	return count


# Builds a big network on [param spots], lets supply run and measures 10 s; checks the
# buildings' CPU budget.
func _measure_network(spots: Array[Vector2], label: String) -> void:
	await start_game()
	var started_usec: int = Time.get_ticks_usec()
	var count: int = _big_network(spots)
	gut.p("%s: built %d buildings in %.1f s real: %s" % [label, count, (Time.get_ticks_usec() - started_usec) / 1e6,
		buildings.network_stats()["built"]])
	assert_gt(count, 650, "the network is late-game sized")
	await run_for(2.0) # Let packets get going.
	var stats: FrameStats = await measure(10.0)
	var network: Dictionary = buildings.network_stats()
	gut.p("After 12 s: queues (repair, ammo, build) %s, packets in flight %s, busiest link load %.2f" % [
		network["queues"], network["in_flight"], network["busiest"][0]["load"] if not network["busiest"].is_empty() else 0.0])
	gut.p("\n" + stats.report(0.5))
	var buildings_ms: float = stats.median_ms(&"buildings_requests") + stats.median_ms(&"buildings_dispatch") \
		+ stats.median_ms(&"buildings_packets")
	assert_lt(buildings_ms, BUILDINGS_BUDGET_MS,
		"buildings CPU per frame (median requests + dispatch + packets) %.1f ms" % buildings_ms)
	assert_lt(stats.p95_ms(&"buildings_dispatch"), BUILDINGS_BUDGET_MS, "dispatch p95")


func test_a_big_grid_network_supplying_ammo_stays_in_budget() -> void:
	await _measure_network(_grid_spots(), "Grid")


func test_big_spoke_chains_supplying_ammo_stay_in_budget() -> void:
	await _measure_network(_spoke_spots(), "Spokes")


## A late run's fight (user's bot run, W17: dispatch spikes of 30-48 ms at ~680 buildings): the
## big grid network with blueprints still queued, under attack from all sides, so turrets
## burn ammo and ask again all the time and enemies wear buildings.
func test_a_big_network_under_attack_stays_in_budget() -> void:
	await start_game()
	var count: int = _big_network(_grid_spots())
	var blueprints: int = 0
	for spot: Vector2 in _grid_spots():
		for around: Vector2 in [Vector2(-10, 0), Vector2(0, -10)]:
			var at: Vector2 = (core_at + spot + around).floor() + Vector2(0.5, 0.5)
			if blueprints < 60 and actions.can_place(at) and buildings.place(at, TURRETS[blueprints % TURRETS.size()]) \
					!= BuildingLayout.NO_BUILDING:
				blueprints += 1
	gut.p("Under attack: %d built, %d blueprints" % [count, blueprints])
	assert_gt(count, 650, "the network is late-game sized")
	await run_for(2.0)
	var stats: FrameStats = FrameStats.new()
	var last_usec: int = Time.get_ticks_usec()
	var next_wave: float = 0.0
	var waves_sent: int = 0
	var left: float = 12.0
	while left > 0.0:
		if left <= 12.0 - next_wave:
			for i: int in 4:
				spawn_horde(250, Vector2.from_angle(TAU * (i + 0.5 * (waves_sent % 2)) / 4.0) * 215.0, 10)
				spawn(enemy(EnemyCatalog.SWARM), 40, Vector2.from_angle(TAU * (i + 0.25) / 4.0) * 215.0, 10)
			waves_sent += 1
			next_wave += 1.5
		await get_tree().process_frame
		var now: int = Time.get_ticks_usec()
		stats.add(FrameCosts.last, now - last_usec)
		last_usec = now
		var step: float = get_process_delta_time()
		left -= step
		game_time += step
	var network: Dictionary = buildings.network_stats()
	gut.p("After the fight: kills %d, queues (repair, ammo, build) %s, packets in flight %s, pool %d" % [
		kills, network["queues"], network["in_flight"], run_state.amount_of(ResourceCatalog.POWER)])
	gut.p("\n" + stats.report(0.5))
	assert_lt(stats.p95_ms(&"buildings_dispatch"), BUILDINGS_BUDGET_MS, "dispatch p95")
	assert_lt(stats.max_ms(&"buildings_dispatch"), 2.0 * BUILDINGS_BUDGET_MS, "dispatch worst frame")
