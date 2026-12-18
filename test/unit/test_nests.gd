extends GutTest
## Nests (user, 2026-12-15): NestDirector's list, growth and rewards; waves streaming out of
## nests (WaveDirector.pick_nests) and the forecast naming them.

var _requests: Array[Array] = []
var _destroyed: Array[Array] = []


func _director() -> NestDirector:
	var director: NestDirector = NestDirector.new()
	add_child_autofree(director)
	_requests.clear()
	_destroyed.clear()
	director.nest_requested.connect(func(slot: int, angle: float, hp: float, size: int, worth: float) -> void:
		_requests.append([slot, angle, hp, size, worth]))
	director.nest_destroyed.connect(func(slot: int, at: Vector2, essence: int) -> void:
		_destroyed.append([slot, at, essence]))
	return director


# Places every requested nest at its angle, 200 px out from the origin (the director's center).
func _place_all(director: NestDirector) -> void:
	var placed: Dictionary[int, Vector2] = {}
	for request: Array in _requests:
		placed[request[0]] = Vector2.from_angle(request[1]) * 200.0
	director.report(0, placed)


func test_a_run_starts_with_two_spread_out_nests() -> void:
	var director: NestDirector = _director()
	director.start(1234)
	assert_eq(_requests.size(), 2)
	assert_eq(_requests[0][0], 0, "first free slot")
	assert_eq(_requests[1][0], 1)
	assert_true(absf(angle_difference(_requests[0][1], _requests[1][1])) >= deg_to_rad(director.spacing_degrees))
	assert_eq(director.placed().size(), 0, "not on the map until the GPU places them")
	_place_all(director)
	assert_eq(director.placed().size(), 2)


func test_destroying_a_nest_pays_essence_and_grows_new_ones() -> void:
	var director: NestDirector = _director()
	director.nests_per_kill = 1.5
	director.start(7)
	_place_all(director)
	_requests.clear()
	director.report(1 << 0, {})
	assert_eq(_destroyed.size(), 1)
	assert_eq(_destroyed[0][2], director.essence_per_nest)
	assert_eq(_requests.size(), 1, "1.5 per kill: one now, the half carries over")
	assert_eq(_requests[0][0], 0, "the freed slot is reused")
	_place_all(director)
	_requests.clear()
	director.report(1 << 1, {})
	assert_eq(_requests.size(), 2, "the carried half makes two this time")


func test_a_new_nest_keeps_away_from_the_one_destroyed() -> void:
	var director: NestDirector = _director()
	director.start_nests = 1
	director.nests_per_kill = 1.0
	director.start(99)
	_place_all(director)
	var killed: float = director.placed()[0]
	_requests.clear()
	director.report(1, {})
	assert_true(absf(angle_difference(_requests[0][1], killed)) >= deg_to_rad(director.spacing_degrees))


func test_nests_never_pass_the_cap() -> void:
	var director: NestDirector = _director()
	director.start_nests = 3
	director.max_nests = 3
	director.nests_per_kill = 3.0
	director.start(5)
	_place_all(director)
	director.report(1, {})
	assert_eq(director.count(), 3)


func test_later_nests_are_tougher() -> void:
	var director: NestDirector = _director()
	director.start_nests = 1
	director.grow_every_waves = 5
	director.start(3)
	director.hp_scale = 4.0
	director.on_wave_started(4)
	assert_eq(_requests.size(), 1, "no growth off the interval")
	director.on_wave_started(5)
	assert_eq(_requests.size(), 2)
	assert_almost_eq(_requests[1][2], director.base_hp * 4.0, 0.01)


func test_a_destroyed_bit_for_an_unplaced_nest_is_ignored() -> void:
	var director: NestDirector = _director()
	director.start(11)
	director.report(1, {})
	assert_eq(_destroyed.size(), 0)
	assert_eq(director.count(), 2)


func test_waves_stream_out_of_standing_nests() -> void:
	var waves: WaveDirector = WaveDirector.new()
	add_child_autofree(waves)
	waves.run_seed = 42
	waves.set_nests({2: 0.0, 5: -PI / 2.0})
	var early: WavePlan = waves.plan_for(1)
	assert_eq(early.site_nests.size(), 1, "one nest before multi_site_from_wave")
	assert_true(early.site_nests[0] in [2, 5])
	assert_almost_eq(early.sites[0], waves.nests[early.site_nests[0]], 0.0001)
	for number: int in range(waves.multi_site_from_wave, waves.multi_site_from_wave + 10):
		var plan: WavePlan = waves.plan_for(number)
		assert_between(plan.site_nests.size(), 1, 2, "never more sites than nests")
		assert_eq(plan.site_nests, waves.plan_for(number).site_nests, "the same plan every time")


func test_without_nests_waves_come_from_directions() -> void:
	var waves: WaveDirector = WaveDirector.new()
	add_child_autofree(waves)
	var plan: WavePlan = waves.plan_for(1)
	assert_eq(plan.site_nests.size(), 0)
	assert_eq(plan.sites.size(), 1)


func test_the_forecast_names_nests() -> void:
	var plan: WavePlan = WavePlan.new(1)
	plan.sites = PackedFloat32Array([-PI / 2.0])
	plan.site_nests = PackedInt32Array([0])
	assert_eq(plan.sites_text(), "From the north burrow")
	plan.sites = PackedFloat32Array([-PI / 2.0, 0.0])
	plan.site_nests = PackedInt32Array([0, 1])
	assert_eq(plan.sites_text(), "From the north and east burrows")


func test_essence_builds_up_without_a_storage_track() -> void:
	var state: RunState = RunState.new()
	add_child_autofree(state)
	state.reset()
	assert_eq(UpgradeCatalog.storage_track(ResourceCatalog.ESSENCE), -1)
	assert_eq(state.capacity_of(ResourceCatalog.ESSENCE), ResourceCatalog.BASE_CAPACITY[ResourceCatalog.ESSENCE])
	assert_eq(state.add(ResourceCatalog.ESSENCE, 10, "Nests"), 10)
	assert_eq(state.amount_of(ResourceCatalog.ESSENCE), 10)


func test_a_burrow_grown_later_waits_sealed_until_the_player_opens_it() -> void:
	var director: NestDirector = _director()
	director.start(3)
	_place_all(director)
	director.on_wave_started(director.grow_every_waves)
	var slot: int = _requests[-1][0]
	_place_all(director)
	assert_true(director.placed().has(slot), "a new burrow grows")
	assert_false(director.sources().has(slot), "it stays dormant in its sealed pocket")
	director.set_open(1 << slot)
	assert_true(director.sources().has(slot), "a source once the player opens its pocket")
