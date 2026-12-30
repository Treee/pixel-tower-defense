extends GutTest
## Fronts (user, 2026-12-30, #80): FrontDirector finds a set number of spots on the map's edge,
## spread evenly and each with a way to the core; WaveDirector sends the flow from all of them,
## and every extra front adds enemies.

const SIZE: int = 64


# A distance field where every cell has a path, or only those [param open] says.
func _field(open: Callable = Callable()) -> PackedFloat32Array:
	var dist: PackedFloat32Array = PackedFloat32Array()
	for y: int in SIZE:
		for x: int in SIZE:
			dist.append(1.0 if not open.is_valid() or open.call(Vector2i(x, y)) else GpuWorld.INF_DIST)
	return dist


func _angle_of(cell: Vector2i) -> float:
	return (Vector2(cell) + Vector2(0.5, 0.5) - Vector2(SIZE, SIZE) * 0.5).angle()


func _director(count: int = 1) -> FrontDirector:
	var director: FrontDirector = FrontDirector.new()
	director.front_count = count
	director.center = Vector2(SIZE, SIZE)
	add_child_autofree(director)
	return director


func test_fronts_stand_on_the_edge_spread_evenly() -> void:
	for count: int in [1, 2, 3, 4, 8]:
		var wanted: PackedFloat32Array = FrontDirector.wanted_angles(0.4, count)
		var spots: Array[Vector2i] = FrontDirector.find_spots(_field(), SIZE, wanted, 4)
		assert_eq(spots.size(), count)
		for i: int in spots.size():
			var inset: int = mini(mini(spots[i].x, spots[i].y), mini(SIZE - 1 - spots[i].x, SIZE - 1 - spots[i].y))
			assert_eq(inset, 4, "on the edge")
			assert_lt(absf(angle_difference(_angle_of(spots[i]), wanted[i])), 0.05, "in its direction")


func test_a_front_goes_where_there_is_a_way_to_the_core() -> void:
	# Only the west half has a path; the wanted direction is east.
	var west: PackedFloat32Array = _field(func(at: Vector2i) -> bool: return at.x < SIZE / 2)
	var spots: Array[Vector2i] = FrontDirector.find_spots(west, SIZE, PackedFloat32Array([0.0]), 4)
	assert_eq(spots.size(), 1)
	assert_lt(spots[0].x, SIZE / 2)


func test_a_cut_off_edge_still_gets_its_front_farther_in() -> void:
	var inner: PackedFloat32Array = _field(func(at: Vector2i) -> bool:
		return Rect2i(10, 10, SIZE - 20, SIZE - 20).has_point(at))
	assert_eq(FrontDirector.find_spots(inner, SIZE, PackedFloat32Array([0.0]), 4).size(), 1)


func test_two_fronts_never_share_a_spot() -> void:
	# One small opening on the edge: only one of two fronts fits.
	var gap: PackedFloat32Array = _field(func(at: Vector2i) -> bool: return at.x < 20 and absi(at.y - SIZE / 2) < 3)
	assert_eq(FrontDirector.find_spots(gap, SIZE, FrontDirector.wanted_angles(0.0, 2), 4).size(), 1)


func test_it_waits_for_the_map_then_opens_its_fronts_once() -> void:
	var director: FrontDirector = _director(2)
	watch_signals(director)
	director.start(7)
	assert_signal_emit_count(director, "flow_wanted", 1)
	director.read_flow(_field(func(_at: Vector2i) -> bool: return false), SIZE, 2.0)
	assert_signal_not_emitted(director, "fronts_found", "no map yet")
	director.read_flow(_field(), SIZE, 2.0)
	director.read_flow(_field(), SIZE, 2.0)
	assert_signal_emit_count(director, "fronts_found", 1, "no new front opens by itself")
	assert_signal_emit_count(director, "front_requested", 2)
	assert_eq(director.sources().size(), 2)


func test_a_run_repeats_its_front() -> void:
	var places: Array[Dictionary] = []
	for run_seed: int in [5, 5, 6]:
		var director: FrontDirector = _director()
		director.start(run_seed)
		director.read_flow(_field(), SIZE, 2.0)
		places.append(director.positions())
	assert_eq(places[0], places[1])
	assert_ne(places[0], places[2])


func test_a_closed_off_front_is_no_source_until_it_opens_again() -> void:
	var director: FrontDirector = _director()
	director.start(5)
	director.read_flow(_field(), SIZE, 2.0)
	assert_eq(director.sources().size(), 1, "a source from the start, before the first report")
	director.set_open(1)
	director.set_open(0)
	assert_eq(director.sources().size(), 0)
	director.set_open(1)
	assert_eq(director.sources().size(), 1)


func test_every_extra_front_adds_enemies() -> void:
	var waves: WaveDirector = WaveDirector.new()
	add_child_autofree(waves)
	waves.fronts = true
	waves.stream = true
	waves.set_nests({0: 0.0})
	var one: int = waves.plan_for(1).total_count()
	assert_eq(waves.flow_scale(), 1.0)
	waves.set_nests({0: 0.0, 1: PI / 2.0, 2: PI})
	assert_eq(waves.flow_scale(), 1.0 + 2.0 * waves.extra_front_share)
	assert_almost_eq(float(waves.plan_for(1).total_count()), one * waves.flow_scale(), 2.0)
	var rates: Dictionary[int, float] = waves.nest_spawn_rates(3.0 * waves.flow_scale(), 0.0)
	assert_almost_eq(rates[0] + rates[1] + rates[2], 3.0 * waves.flow_scale(), 0.001)


func test_the_forecast_names_every_front() -> void:
	var waves: WaveDirector = WaveDirector.new()
	add_child_autofree(waves)
	waves.fronts = true
	waves.set_nests({0: -PI / 2.0, 1: 0.0})
	var plan: WavePlan = waves.plan_for(1)
	assert_eq(plan.site_nests.size(), 2, "both, from the first level on")
	assert_string_starts_with(plan.sites_text(), "From the ")
	assert_does_not_have(Array(plan.sites_text().split(" ")), "burrows")


func test_the_bot_faces_the_front_without_an_expedition() -> void:
	var bot: BotPlayer = BotPlayer.new()
	autofree(bot)
	assert_eq(bot._threat(), Vector2.INF)
	bot.set_edge_fronts([Vector2(500, 10)] as Array[Vector2])
	assert_eq(bot._threat(), Vector2(500, 10))
	assert_eq(bot._target_nest(), Vector2.INF, "nothing to walk to")
