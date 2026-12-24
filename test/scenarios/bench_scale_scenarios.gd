extends ScenarioTest
## Scale bench (user, 2026-12-23: the goal is 100k turrets): fills a 2048² blank map with N
## buildings packed at the minimum spacing (a transmitter every 24 px, a generator every 9th
## spot, turrets for the rest), all built, then times each CPU part (FrameCosts) idle, while
## magazines loaded, and in a fight. It reports rather than judges: the numbers say which
## part breaks first as N grows. A bench, not a test (the bench_ prefix keeps it out of the
## normal run): `.\test\scenarios\run_scenarios.ps1 -Bench -Test 10k`, one step at a time.
##
## A 1024² map holds at most ~29,000 buildings at 6 px spacing, so 100k needs 2048².

## World side for every step (rounded to the arena step by ScenarioTest).
const WORLD: int = 2048
## Spots on a square grid this far apart (Buildings.spacing).
const STEP: float = 6.0
## A transmitter on every RELAY_EVERY-th grid line both ways (24 px apart, link range 28).
const RELAY_EVERY: int = 4
const GENERATOR_EVERY: int = 9
const TURRETS: Array[int] = [BuildingCatalog.GUN, BuildingCatalog.RAIL, BuildingCatalog.MORTAR, BuildingCatalog.PULSE]
## Seconds measured in each phase.
const MEASURE_SECONDS: float = 3.0


func before_each() -> void:
	arena = WORLD


# Grid spots round the core, nearest first, enough for [param count] buildings (with a margin
# for the ones the core's clearance leaves out). Each is [offset, is_relay].
static func _spots(count: int) -> Array[Array]:
	var half: int = ceili(sqrt(count * 1.05 + 200.0) * 0.5)
	var spots: Array[Array] = []
	for y: int in range(-half, half + 1):
		for x: int in range(-half, half + 1):
			spots.append([Vector2(x, y) * STEP, x % RELAY_EVERY == 0 and y % RELAY_EVERY == 0])
	spots.sort_custom(func(a: Array, b: Array) -> bool: return (a[0] as Vector2).length() < (b[0] as Vector2).length())
	return spots


# Fills the map with [param count] built buildings: transmitters first (timed apart: finishing
# one used to rebuild the whole network, 15.7 ms each at 100k until 2026-12-23), then
# generators and turrets. Prints how long each stage took. Returns how many stand.
func _fill(count: int) -> int:
	var spots: Array[Array] = _spots(count)
	var relays: Array[Vector2] = []
	var others: Array[Vector2] = []
	for spot: Array in spots:
		if spot[1]:
			relays.append(spot[0])
		else:
			others.append(spot[0])
	var placed: int = 0
	var started: int = Time.get_ticks_usec()
	for offset: Vector2 in relays:
		if placed >= count:
			break
		if place_built(offset, BuildingCatalog.TRANSMITTER) != BuildingLayout.NO_BUILDING:
			placed += 1
	var relay_count: int = placed
	var relays_usec: int = Time.get_ticks_usec() - started
	started = Time.get_ticks_usec()
	var turn: int = 0
	for offset: Vector2 in others:
		if placed >= count:
			break
		var kind: int = BuildingCatalog.GENERATOR if turn % GENERATOR_EVERY == 0 else TURRETS[turn % TURRETS.size()]
		var slot: int = place_built(offset, kind)
		if slot != BuildingLayout.NO_BUILDING:
			placed += 1
			turn += 1
			if BuildingCatalog.is_turret(kind):
				_load(slot, kind)
	gut.p("Setup: %d transmitters in %.1f s (%.2f ms each), %d others in %.1f s (%.3f ms each)" % [
		relay_count, relays_usec / 1e6, relays_usec / 1000.0 / maxi(relay_count, 1),
		placed - relay_count, (Time.get_ticks_usec() - started) / 1e6,
		(Time.get_ticks_usec() - started) / 1000.0 / maxi(placed - relay_count, 1)])
	return placed


# Loads [param slot]'s magazine full: the pool can't refill thousands of turrets at once (each
# takes Buildings.refill_rate), and the bench is about running costs, not the economy.
func _load(slot: int, kind: int) -> void:
	var magazine: float = buildings.magazine_of(kind)
	buildings._ammo[slot] = magazine
	world.add_ammo(slot, magazine)


# Time and report one phase.
func _phase(label: String) -> FrameStats:
	var stats: FrameStats = await measure(MEASURE_SECONDS)
	gut.p("--- %s: %d frames in %.1f s game time, frame median %.1f ms, p95 %.1f ms, max %.1f ms" % [
		label, stats.frame_count(), MEASURE_SECONDS, stats.median_ms(&"frame"), stats.p95_ms(&"frame"),
		stats.max_ms(&"frame")])
	gut.p(stats.report(0.2))
	return stats


# The whole bench for [param count] buildings.
func _bench(count: int) -> void:
	await start_game()
	var placed: int = _fill(count)
	var half: float = sqrt(float(placed)) * STEP * 0.5
	gut.p("Scale %d: %d buildings standing on %d² (grid ±%.0f px); GPU slots in use %d of %d" % [
		count, placed, world_px, half, world.get("_placed_turrets"), world.max_turrets])
	assert_gt(placed, int(count * 0.98), "the map holds them all")
	# The first frame carries the whole setup's costs (it all runs in one frame): skip it.
	await get_tree().process_frame
	await _phase("idle, magazines loaded")
	var at_edge: float = minf(half + 24.0, world_px * 0.5 - 8.0)
	for i: int in 4:
		spawn_horde(2000, Vector2.from_angle(TAU * i / 4.0) * at_edge, 10)
		spawn(enemy(EnemyCatalog.SWARM), 200, Vector2.from_angle(TAU * (i + 0.5) / 4.0) * at_edge, 10)
	await _phase("fight at the edges")
	# Zoomed in on an edge (4 screen px per world px): bars, level dots and flow dots are drawn
	# here, only for what is on screen (Buildings.detail_min_zoom).
	look_at(Vector2(at_edge - 40.0, 0.0), main.get_viewport_rect().size.y / 8.0)
	await _phase("fight, zoomed in on an edge")
	gut.p("Kills %d, core damage %d" % [kills, core_damage])
	assert_gt(kills, 0, "the turrets fight")


func test_scale_2k() -> void:
	await _bench(2000)


func test_scale_10k() -> void:
	await _bench(10000)


func test_scale_30k() -> void:
	await _bench(30000)


func test_scale_100k() -> void:
	await _bench(100000)
