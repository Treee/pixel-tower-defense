extends GutTest
## Noise (user, 2026-12-17; DESIGN.md "Stream, surges and noise"): NoiseMap spreads and fades;
## nests stream harder and bring surges early when stirred; dens grow restless and wake.


func test_noise_spreads_to_neighbours_and_keeps_its_total_until_it_fades() -> void:
	var map: NoiseMap = NoiseMap.new(256, 16.0, 1000000.0, 2.0)
	map.add(Vector2(128, 128), 100.0)
	assert_almost_eq(map.level_at(Vector2(128, 128)), 100.0, 0.001)
	assert_eq(map.level_at(Vector2(160, 128)), 0.0)
	map.step(5.0)
	assert_lt(map.level_at(Vector2(128, 128)), 100.0, "the source cell gives noise away")
	assert_gt(map.level_at(Vector2(160, 128)), 0.0, "two cells out hears it")
	assert_gt(map.level_at(Vector2(144, 128)), map.level_at(Vector2(160, 128)), "closer is louder")
	assert_almost_eq(map.total(), 100.0, 0.01, "spreading keeps the total")


func test_noise_fades_by_half_life_and_never_leaves_the_map() -> void:
	var map: NoiseMap = NoiseMap.new(64, 16.0, 10.0, 2.0)
	map.add(Vector2(1, 1), 80.0) # A corner: spreading must not lose any over the edge.
	map.step(10.0)
	assert_almost_eq(map.total(), 40.0, 0.01, "half after one half-life")
	map.add(Vector2(-5, 3), 50.0)
	map.add(Vector2(70, 3), 50.0)
	assert_almost_eq(map.total(), 40.0, 0.01, "noise outside the world is ignored")


func test_spreading_is_the_same_in_one_step_or_many() -> void:
	var one: NoiseMap = NoiseMap.new(128, 16.0, 60.0, 2.0)
	var many: NoiseMap = NoiseMap.new(128, 16.0, 60.0, 2.0)
	one.add(Vector2(64, 64), 100.0)
	many.add(Vector2(64, 64), 100.0)
	one.step(4.0)
	for i: int in 8:
		many.step(0.5)
	assert_almost_eq(one.level_at(Vector2(96, 64)), many.level_at(Vector2(96, 64)), 0.5)


# A 16 × 16 cell map (256 px) that is solid rock except row 8: a tunnel running east-west.
func _tunnel_map() -> NoiseMap:
	var map: NoiseMap = NoiseMap.new(256, 16.0, 1000000.0, 2.0)
	var open: PackedFloat32Array = PackedFloat32Array()
	open.resize(map.size() * map.size())
	for x: int in map.size():
		open[8 * map.size() + x] = 1.0
	map.set_openness(open)
	return map


func test_stone_dampens_noise_so_it_runs_along_tunnels() -> void:
	var map: NoiseMap = _tunnel_map()
	map.add(Vector2(8, 8) * 16.0, 100.0)
	map.step(10.0)
	var along: float = map.level_at(Vector2(11, 8) * 16.0) # Three cells down the tunnel.
	var through: float = map.level_at(Vector2(8, 11) * 16.0) # Three cells into the rock.
	assert_gt(along, 0.5, "the tunnel carries it")
	assert_gt(through, 0.0, "rock still lets a little through")
	assert_gt(along, through * 20.0, "far more along the tunnel than through rock")
	assert_almost_eq(map.total(), 100.0, 0.01, "damping moves noise, it doesn't lose any")


func test_openness_is_read_from_the_solid_mask_a_few_rows_at_a_time() -> void:
	# 64 px of stone with an 8 px open tunnel across rows 20-27 (cell row 1).
	var terrain: PackedByteArray = PackedByteArray()
	terrain.resize(64 * 64 * 4)
	for y: int in 64:
		for x: int in 64:
			terrain[(y * 64 + x) * 4] = PixelMaterial.STONE if y < 20 or y > 27 else PixelMaterial.EMPTY
	var masks: WorldMasks = WorldMasks.from_terrain(terrain, 64)
	var map: NoiseMap = NoiseMap.new(64, 16.0)
	map.update_openness(masks, 1)
	assert_eq(map.openness_at(Vector2(8, 8)), 0.0, "row 0 is solid")
	assert_eq(map.openness_at(Vector2(8, 24)), 1.0, "row 1 not read yet")
	map.update_openness(masks, 3)
	assert_almost_eq(map.openness_at(Vector2(8, 24)), 0.5, 0.001, "the tunnel fills two of four sample rows")
	assert_eq(map.openness_at(Vector2(8, 56)), 0.0)


func test_overlay_image_is_one_pixel_per_cell() -> void:
	var map: NoiseMap = NoiseMap.new(64, 16.0)
	map.add(Vector2(20, 4), 40.0)
	var colors: Gradient = NoiseLayer.new().ramp
	var image: Image = map.to_image(40.0, colors)
	assert_eq(image.get_size(), Vector2i(4, 4))
	assert_eq(image.get_pixel(1, 0).to_rgba32(), colors.sample(1.0).to_rgba32(), "full noise has the loudest color")
	assert_eq(image.get_pixel(3, 3).to_rgba32(), colors.sample(0.0).to_rgba32(), "silence is clear")
	assert_eq(image.get_pixel(3, 3).a, 0.0)
	map.add(Vector2(4, 60), 40.0 * 0.36)
	assert_eq(colors.sample(0.0).a, 0.0, "the ramp starts clear")
	var middle: Color = map.to_image(40.0, colors).get_pixel(0, 3)
	assert_almost_eq(middle.b, colors.sample(0.6).b, 0.01, "the square root of its share picks the color")
	assert_almost_eq(middle.a, colors.sample(0.6).a, 0.01)


func _nests() -> NestDirector:
	var director: NestDirector = NestDirector.new()
	add_child_autofree(director)
	director.start(7)
	director.report(0, {0: Vector2(32, 32), 1: Vector2(224, 224)})
	return director


func test_a_nest_stirs_up_under_noise_and_calms_slower() -> void:
	var director: NestDirector = _nests()
	var map: NoiseMap = NoiseMap.new(256, 16.0, 1000000.0, 0.0) # No spreading: noise stays put.
	map.add(Vector2(32, 32), director.noise_full * 2.0)
	assert_almost_eq(director.rate_of(0), director.quiet_rate, 0.001, "an undisturbed nest streams at the quiet rate")
	director.listen(map, director.rise_seconds * 0.5)
	assert_almost_eq(director.activity_of(0), 0.5, 0.001)
	director.listen(map, director.rise_seconds)
	assert_almost_eq(director.activity_of(0), 1.0, 0.001, "never past full")
	assert_almost_eq(director.rate_of(0), director.stirred_rate, 0.001)
	assert_eq(director.activity_of(1), 0.0, "the far nest heard nothing")
	map.clear()
	director.listen(map, director.rise_seconds)
	assert_gt(director.activity_of(0), 0.5, "it calms more slowly than it stirs")


func test_partial_noise_stirs_a_nest_part_way() -> void:
	assert_almost_eq(NestDirector.approach(0.0, 0.25, 100.0, 30.0, 90.0), 0.25, 0.001)
	assert_almost_eq(NestDirector.approach(1.0, 0.25, 9.0, 30.0, 90.0), 0.9, 0.001)


func _dens() -> Array:
	var director: DenDirector = DenDirector.new()
	add_child_autofree(director)
	director.set_physics_process(false)
	director.min_dens = 1
	director.max_dens = 1
	var events: Array[String] = []
	director.den_stirring.connect(func(_index: int, _at: Vector2) -> void: events.append("stirring"))
	director.den_woke.connect(func(_index: int, _at: Vector2, _horde: int) -> void: events.append("woke"))
	director.start(5)
	director.report(0, {DenDirector.FIRST_SLOT: Vector2(100, 100)})
	return [director, events]


func test_noise_makes_a_den_stir_then_wake() -> void:
	var made: Array = _dens()
	var director: DenDirector = made[0]
	var events: Array[String] = made[1]
	var map: NoiseMap = NoiseMap.new(256, 16.0, 1000000.0, 0.0)
	map.add(Vector2(100, 100), director.noise_full)
	director.listen(map, director.fill_seconds * 0.4)
	assert_almost_eq(director.restless_of(0), 0.4, 0.001)
	assert_eq(events, [] as Array[String])
	director.listen(map, director.fill_seconds * 0.2)
	assert_eq(events, ["stirring"] as Array[String], "warned once past stir_at")
	director.listen(map, director.fill_seconds * 0.1)
	assert_eq(events.size(), 1, "not warned twice")
	director.listen(map, director.fill_seconds)
	assert_eq(events, ["stirring", "woke"] as Array[String])
	assert_eq(director.state_of(0), DenDirector.State.POURING)


func test_a_den_calms_under_quiet_and_faint_noise_fills_slower() -> void:
	var made: Array = _dens()
	var director: DenDirector = made[0]
	assert_almost_eq(director.restless_after(0.5, 0.0, director.calm_seconds * 0.25), 0.25, 0.001, "quiet calms")
	assert_almost_eq(director.restless_after(0.0, director.noise_full * 0.5, director.fill_seconds * 0.5), 0.25, 0.001,
		"half the noise fills half as fast")
	assert_eq(director.restless_after(0.2, director.noise_calm * 0.5, 1.0), 0.2 - 1.0 / director.calm_seconds)


func test_with_noise_off_a_nest_streams_at_its_normal_rate() -> void:
	var director: NestDirector = _nests()
	director.hears_noise = false
	watch_signals(director)
	var map: NoiseMap = NoiseMap.new(256, 16.0, 1000000.0, 0.0)
	map.add(Vector2(32, 32), director.noise_full * 2.0)
	director.listen(map, director.rise_seconds)
	assert_eq(director.activity_of(0), 0.0, "it hears nothing")
	assert_eq(director.rate_of(0), 1.0, "not the quiet rate")
	assert_signal_not_emitted(director, "rates_changed")


func test_with_noise_off_only_a_hit_or_a_building_wakes_a_den() -> void:
	for by_hit: bool in [true, false]:
		var made: Array = _dens()
		var director: DenDirector = made[0]
		var events: Array[String] = made[1]
		director.hears_noise = false
		var map: NoiseMap = NoiseMap.new(256, 16.0, 1000000.0, 0.0)
		map.add(Vector2(100, 100), director.noise_full)
		director.listen(map, director.fill_seconds * 2.0)
		assert_eq(events, [] as Array[String], "it slept through the noise")
		if by_hit:
			director.on_hit(1 << DenDirector.FIRST_SLOT)
		else:
			director.on_building_built(1, Vector2(110, 100), BuildingCatalog.GUN)
		assert_eq(events, ["woke"] as Array[String], "by a hit" if by_hit else "by a building")


func _stream() -> WaveDirector:
	var director: WaveDirector = autofree(WaveDirector.new())
	director.nests = {0: 0.0, 1: PI} as Dictionary[int, float]
	return director


func test_the_stream_splits_by_nest_rates() -> void:
	var director: WaveDirector = _stream()
	director.set_nest_rates({0: 0.5, 1: 3.0} as Dictionary[int, float])
	var rates: Dictionary[int, float] = director.nest_spawn_rates(10.0, 0.0)
	assert_almost_eq(rates[0], 2.5, 0.001, "quiet nest: half its even share")
	assert_almost_eq(rates[1], 15.0, 0.001, "stirred nest: three times")
	director.set_nest_rates({0: 0.5, 1: 0.5} as Dictionary[int, float])
	rates = director.nest_spawn_rates(10.0, 0.0)
	assert_almost_eq(rates[0] + rates[1], 5.0, 0.001, "all quiet: half the stream")


func test_a_stirred_nest_brings_the_surge_early_and_from_its_side() -> void:
	var director: WaveDirector = _stream()
	director.set_nest_rates({0: 0.5, 1: 0.5} as Dictionary[int, float])
	assert_eq(director.surge_clock(), 1.0, "quiet nests never slow the clock")
	director.set_nest_rates({0: 0.5, 1: 2.5} as Dictionary[int, float])
	assert_eq(director.surge_clock(), 2.5)
	assert_eq(director.surge_nest(), 1)
	var rates: Dictionary[int, float] = director.nest_spawn_rates(10.0, 20.0)
	assert_almost_eq(rates[1], 32.5, 0.001, "the surge comes out of the stirred nest")
	assert_eq((autofree(WaveDirector.new()) as WaveDirector).nest_spawn_rates(10.0, 0.0).size(), 0, "no nests: no split")


func test_hover_texts_leave_noise_out_when_it_is_off() -> void:
	assert_eq(WorldText.nest(0.0, 1.0, false)["status"], "Active")
	var den: Dictionary = WorldText.den(DenDirector.State.ASLEEP, 300, "Swarm", 0.0, 0.5, false)
	assert_eq(den["status"], "Asleep: about 300 enemies inside")
	for line: String in den["lines"]:
		assert_false(line.contains("noise"), line)


func test_hover_texts_for_stirred_nests_and_restless_dens() -> void:
	assert_eq(WorldText.nest(0.0, 0.5)["status"], "Quiet")
	assert_eq(WorldText.nest(0.8, 2.5)["status"], "Stirred up: 80%")
	assert_eq(WorldText.den(DenDirector.State.ASLEEP, 300, "Swarm", 0.6, 0.5)["status"], "Stirring: about 300 enemies inside")
	assert_has(WorldText.den(DenDirector.State.ASLEEP, 300, "Swarm", 0.2)["lines"], "Restless from noise: 20%")
