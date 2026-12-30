extends ScenarioTest
## What the map overlays cost, on the full map: Firepower with about 500 turrets, Enemy routes
## with its readback of the distance field, and which burrows Enemy routes finds a way from.
## Reports numbers.

const TURRET_COUNT: int = 500
const TURRETS: Array[int] = [BuildingCatalog.GUN, BuildingCatalog.RAIL, BuildingCatalog.MORTAR, BuildingCatalog.PULSE]
const STEP: float = 8.0
const SEEDS: Array[int] = [4242, 11, 987, 1, 2, 3, 5, 77, 1234, 31337]
## Real seconds measured per phase (the overlays refresh in real time, and a run is faster than
## that), and rebuilds or readbacks timed on their own.
const MEASURE_SECONDS: float = 10.0
const ROUNDS: int = 10


func before_each() -> void:
	arena = 0 # The full map.


func _measure_real(seconds: float) -> FrameStats:
	var stats: FrameStats = FrameStats.new()
	var last: int = Time.get_ticks_usec()
	var end: int = last + roundi(seconds * 1e6)
	while last < end:
		await next_frame()
		var now: int = Time.get_ticks_usec()
		stats.add(FrameCosts.last, now - last)
		last = now
	return stats


static func _timing(values: Array[float]) -> String:
	values.sort()
	return "median %.2f ms, max %.2f ms (%d)" % [values[floori(values.size() * 0.5)], values[-1], values.size()]


func test_firepower_cost_at_500_turrets() -> void:
	await start_game()
	var slots: Array[int] = []
	var half: int = 13
	for y: int in range(-half, half + 1):
		for x: int in range(-half, half + 1):
			if slots.size() >= TURRET_COUNT:
				break
			var slot: int = place_built(Vector2(x, y) * STEP, TURRETS[slots.size() % TURRETS.size()])
			if slot != BuildingLayout.NO_BUILDING:
				slots.append(slot)
	assert_eq(slots.size(), TURRET_COUNT, "all turrets fit")
	main.map_overlays.set_chosen(&"")
	var off: FrameStats = await _measure_real(MEASURE_SECONDS)
	main.map_overlays.set_chosen(&"firepower")
	await run_for(2.0)
	var quiet: FrameStats = await _measure_real(MEASURE_SECONDS)
	gut.p("frame, overlay off: median %.2f, max %.2f ms; shown, nothing changing: median %.2f, max %.2f; its check: max %.2f ms" % [
		off.median_ms(FrameStats.FRAME), off.max_ms(FrameStats.FRAME), quiet.median_ms(FrameStats.FRAME),
		quiet.max_ms(FrameStats.FRAME), quiet.max_ms(&"overlay")])
	var layer: FirepowerLayer = main.map_overlays.layer(&"firepower") as FirepowerLayer
	var starts: Array[float] = []
	var builds: Array[float] = []
	for round_index: int in ROUNDS:
		layer.shown(true) # Forgets the last picture.
		var started: int = Time.get_ticks_usec()
		main.map_overlays.refresh()
		starts.append((Time.get_ticks_usec() - started) / 1000.0)
		layer.built_field(true)
		builds.append((Time.get_ticks_usec() - started) / 1000.0)
	gut.p("rebuild with %d turrets: main thread %s; until built %s" % [slots.size(), _timing(starts), _timing(builds)])
	await _measure_real(0.1) # The loop above ran in one frame: let its costs pass.
	var worst: Array[float] = []
	for round_index: int in ROUNDS:
		layer.shown(true)
		main.map_overlays.refresh()
		worst.append((await _measure_real(0.3)).max_ms(&"overlay"))
	gut.p("worst frame of a rebuild, overlay part: %s" % _timing(worst))


func test_routes_cost_on_the_surface() -> void:
	await start_game(false)
	var nests: NestDirector = main.nest_director
	await run_until(func() -> bool: return not nests.placed().is_empty(), 10.0)
	await run_for(5.0)
	main.map_overlays.set_chosen(&"")
	var off: FrameStats = await _measure_real(MEASURE_SECONDS)
	main.map_overlays.set_chosen(&"routes")
	await run_for(3.0)
	var on: FrameStats = await _measure_real(MEASURE_SECONDS)
	await snap("routes")
	var layer: RoutesLayer = main.map_overlays.layer(&"routes") as RoutesLayer
	var builds: Array[float] = []
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(world.flow_size() * world.flow_size() * 4)
	var unpack: Array[float] = []
	for round_index: int in ROUNDS:
		layer.field()
		await world.flow_read
		var started: int = Time.get_ticks_usec()
		layer.built_field(true)
		builds.append((Time.get_ticks_usec() - started) / 1000.0)
		started = Time.get_ticks_usec()
		bytes.to_float32_array()
		unpack.append((Time.get_ticks_usec() - started) / 1000.0)
	gut.p("field %d², %d KB; frame off: median %.2f, p95 %.2f, max %.2f ms; on: median %.2f, p95 %.2f, max %.2f ms" % [
		world.flow_size(), bytes.size() / 1024, off.median_ms(FrameStats.FRAME), off.p95_ms(FrameStats.FRAME),
		off.max_ms(FrameStats.FRAME), on.median_ms(FrameStats.FRAME), on.p95_ms(FrameStats.FRAME), on.max_ms(FrameStats.FRAME)])
	gut.p("overlay part per frame while shown: max %.2f ms" % on.max_ms(&"overlay"))
	var pictures: Array[float] = []
	for round_index: int in ROUNDS:
		var started: int = Time.get_ticks_usec()
		RoutesLayer.to_image(layer.counts, world.flow_size(), layer.ramp)
		pictures.append((Time.get_ticks_usec() - started) / 1000.0)
	gut.p("of the build, the picture alone: %s" % _timing(pictures))
	gut.p("build on the worker: %s; unpack the readback: %s" % [_timing(builds), _timing(unpack)])


# How many of the burrows have a route to the core, and what is known of those without one.
func _untraced(map_seed: int) -> PackedStringArray:
	world.request_flow_read()
	var dist: PackedFloat32Array = await world.flow_read
	var size: int = world.flow_size()
	var missing: PackedStringArray = PackedStringArray()
	for slot: int in world.structure_positions:
		var at: Vector2 = world.structure_positions[slot]
		var start: Vector2i = Vector2i((at / world.cell_px).floor())
		var path: PackedInt32Array = RoutesLayer.trace_route(dist, size, start)
		var ends: float = INF
		if path.size() > 1:
			var last: int = path[path.size() - 1]
			ends = (Vector2(last % size, floori(last / float(size))) * world.cell_px).distance_to(core_at)
		if ends > 20.0:
			missing.append("seed %d %s %d at %s: route %d cells, ends %.0f px from the core, distance %.0f, open %s" % [
				map_seed, "den" if slot >= GpuWorld.NEST_SLOTS else "nest", slot, at.round(), path.size(), ends,
				dist[start.y * size + start.x], world.open_structures & (1 << slot) != 0])
	return missing


func test_burrows_with_and_without_a_route() -> void:
	for map_seed: int in SEEDS:
		await start_game(false, false, Callable(), -1.0, map_seed)
		var missing: PackedStringArray = PackedStringArray()
		for look: int in 12:
			missing = await _untraced(map_seed)
			gut.p("seed %d, tick %d: %d of %d without a route" % [map_seed, world.get("_frame"), missing.size(), world.structure_positions.size()])
			if look > 1 and missing.is_empty():
				break
			await run_for(0.1 if look < 6 else 3.0)
		for line: String in missing:
			gut.p(line)
		assert_gt(world.structure_positions.size(), 0, "the map has burrows")
		main.queue_free()
		main = null
		await get_tree().process_frame
		await get_tree().process_frame
