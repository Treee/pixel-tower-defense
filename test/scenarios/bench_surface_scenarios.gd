extends ScenarioTest
## What the surface world's trees and pockets cost, and what pockets do to the bot (issue #4).
## Numbers only, on the full 1024² map:
##   .\test\scenarios\run_scenarios.ps1 -Bench -Select bench_surface

const TICKS: int = 240
const MAPS: int = 12
## Pockets stamped round the core for the bot to run into, and how long it plays.
const POCKET_RINGS: Array[float] = [40.0, 58.0, 76.0]
const POCKETS_PER_RING: int = 8
const BOT_MINUTES: float = 8.0
const SPEED: float = 3.0
const RUN_SEEDS: Array[int] = [4242, 1717]

var _gpu_ms: Array[float] = []


func before_each() -> void:
	arena = 0


# GPU ms of each tick over [param ticks], calling [param each] before every one.
func _gpu_times(ticks: int, each: Callable) -> Array[float]:
	await run_for(0.5)
	_gpu_ms.clear()
	for i: int in ticks:
		each.call()
		await get_tree().physics_frame
	return _gpu_ms.duplicate()


static func _timing(values: Array[float]) -> String:
	var sorted: Array[float] = values.duplicate()
	sorted.sort()
	return "median %.2f, p95 %.2f, max %.2f ms (%d)" % [sorted[floori(sorted.size() * 0.5)],
		sorted[floori(sorted.size() * 0.95)], sorted[-1], sorted.size()]


func test_brush_painting_cost() -> void:
	await start_game(false)
	world.gpu_time_measured.connect(func(ms: float) -> void: _gpu_ms.append(ms))
	await run_for(3.0)
	var spot: Vector2i = Vector2i(core_at) + Vector2i(60, 0)
	var idle: Array[float] = await _gpu_times(TICKS, func() -> void: pass)
	var painting: Array[float] = await _gpu_times(TICKS, func() -> void: world.paint(spot, 3, PixelMaterial.WALL))
	gut.p("GPU a tick: idle %s | a brush stroke every tick %s" % [_timing(idle), _timing(painting)])
	pass_test("numbers only")


## The generator's tick with and without pockets (their chance at 0 skips the rock checks).
func test_generator_pocket_cost() -> void:
	await start_game(false)
	world.gpu_time_measured.connect(func(ms: float) -> void: _gpu_ms.append(ms))
	await run_for(2.0)
	var table: PackedByteArray = BiomeCatalog.to_bytes()
	var none: PackedByteArray = table.duplicate()
	for id: int in BiomeCatalog.count():
		none.encode_float(id * BiomeCatalog.BIOME_BYTES + BiomeCatalog.COLORS_BYTES + 15 * 4, 0.0)
	for bytes: PackedByteArray in [table, none, table, none]:
		world._rd.buffer_update(world._biome_table_buf, 0, bytes.size(), bytes)
		var spikes: Array[float] = []
		for i: int in MAPS:
			_gpu_ms.clear()
			world.regenerate(4242)
			await run_for(0.5)
			spikes.append(_gpu_ms.max())
		gut.p("making the map, pockets %s: %s" % ["on" if bytes == table else "off", _timing(spikes)])
	pass_test("numbers only")


## The bot on the same map and seed, with and without pockets where it builds.
func test_bot_on_pockets() -> void:
	for run_seed: int in RUN_SEEDS:
		for with_pockets: bool in [false, true]:
			await _bot_on_pockets(run_seed, with_pockets)
	pass_test("numbers only")


func _bot_on_pockets(run_seed: int, with_pockets: bool) -> void:
	core_pickup = true
	await start_game(false, true, Callable(), -1.0, 4242, run_seed)
	Engine.max_fps = 0
	var spots: Array[Vector2] = []
	for ring: int in POCKET_RINGS.size():
		for i: int in POCKETS_PER_RING:
			spots.append(core_at + Vector2.from_angle(TAU * (i + 0.5 * (ring % 2)) / POCKETS_PER_RING) * POCKET_RINGS[ring])
	if with_pockets:
		for i: int in spots.size():
			world.debug_stamp_pocket(spots[i], 5.5, i % 2 == 0)
	var built: Array[int] = [0, 0] # All, on a pocket's spot.
	var lost: Array[int] = [0, 0]
	var near_spot: Callable = func(at: Vector2) -> int:
		for spot: Vector2 in spots:
			if at.distance_to(spot) < 9.0:
				return 1
		return 0
	buildings.building_built.connect(func(_slot: int, at: Vector2, _kind: int, _ammo: float, _ore: float, _xp: float,
			_wear: float) -> void:
		built[near_spot.call(at)] += 1)
	buildings.building_ruined.connect(func(slot: int) -> void:
		lost[near_spot.call(buildings.layout.position_of(slot))] += 1)
	waves.set_stream(true)
	main.bot_player.set_active(true)
	main.set_time(false, SPEED)
	game_time = 0.0
	await run_until(func() -> bool: return run_state.core_hp <= 0, BOT_MINUTES * 60.0)
	gut.p("run %d, pockets %s: L%d after %.1f min, core %d, %d kills | on the spots: %d built, %d ruined | elsewhere: %d built, %d ruined" % [
		run_seed, "on" if with_pockets else "off", waves.wave, game_time / 60.0, run_state.core_hp, kills,
		built[1], lost[1], built[0], lost[0]])
	await snap("%d_%s" % [run_seed, "on" if with_pockets else "off"])
	main.queue_free()
	main = null
	await get_tree().process_frame
	await get_tree().process_frame
	MapSetup.clear()
	Engine.time_scale = 1.0
