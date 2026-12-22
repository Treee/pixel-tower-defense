extends GutTest
## Dens (user, 2026-12-15): placement requests, waking by nearby buildings, the ramp of the
## horde pouring out, waiting for a free horde group, emptying, the den boss (user, 2026-12-17)
## and crumbling.

var _requests: Array[Array] = []
var _woke: Array[Array] = []
var _states: Array[Array] = []
var _loaded: Array[Array] = []
var _spawned: Dictionary[int, int] = {}
var _destroyed: Array[Array] = []
var _bosses: Array[Array] = []


func _director(dens: int = 6) -> DenDirector:
	var director: DenDirector = DenDirector.new()
	add_child_autofree(director)
	director.set_physics_process(false)
	director.min_dens = dens
	director.max_dens = dens
	_requests.clear()
	_woke.clear()
	_states.clear()
	_loaded.clear()
	_spawned.clear()
	_destroyed.clear()
	_bosses.clear()
	director.den_requested.connect(func(index: int, angle: float, _hp: float, _size: int, _worth: float) -> void:
		_requests.append([index, angle]))
	director.den_woke.connect(func(index: int, at: Vector2, horde: int) -> void: _woke.append([index, at, horde]))
	director.den_state_changed.connect(func(index: int, _hp: float, _size: int, _worth: float, awake: bool, empty: bool) -> void:
		_states.append([index, awake, empty]))
	director.horde_loaded.connect(func(group: int, variants: Array[EnemyVariant], hp_scale: float, index: int) -> void:
		_loaded.append([group, variants, hp_scale, index]))
	director.horde_spawn_requested.connect(func(group: int, counts: Array[int]) -> void:
		for amount: int in counts:
			_spawned[group] = _spawned.get(group, 0) + amount)
	director.den_destroyed.connect(func(index: int, at: Vector2) -> void: _destroyed.append([index, at]))
	director.boss_released.connect(func(index: int, boss: EnemyVariant, hp_scale: float) -> void:
		_bosses.append([index, boss, hp_scale]))
	return director


# Places den [param index] at [param at] (as the GPU would report it).
func _place(director: DenDirector, index: int, at: Vector2) -> void:
	director.report(0, {DenDirector.FIRST_SLOT + index: at})


func test_a_run_starts_with_dens_spread_round_the_map() -> void:
	var director: DenDirector = _director(8)
	director.start(321)
	assert_eq(_requests.size(), 8)
	var angles: Array[float] = []
	for request: Array in _requests:
		angles.append(request[1])
	angles.sort()
	for i: int in angles.size():
		var gap: float = absf(angle_difference(angles[i], angles[(i + 1) % angles.size()]))
		assert_true(gap > TAU / 8.0 * 0.3, "one per sector, never bunched")


func test_each_den_rolls_its_own_composition() -> void:
	var director: DenDirector = _director()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 9
	var recipe: Array[EnemyVariant] = director.roll_recipe(rng)
	assert_between(recipe.size(), 1, 3)
	var shares: int = 0
	for variant: EnemyVariant in recipe:
		shares += variant.count
		assert_false(variant.kind == EnemyCatalog.FLYER and variant.has(EnemyVariant.SAPPER), "no flying sappers")
	assert_almost_eq(shares, 100, 2, "shares in hundredths")


func test_a_building_nearby_wakes_a_den() -> void:
	var director: DenDirector = _director(1)
	director.start(5)
	_place(director, 0, Vector2(400, 100))
	director.on_building_built(3, Vector2(300, 100), BuildingCatalog.GUN)
	assert_eq(_woke.size(), 0, "100 px away: still asleep")
	director.on_building_built(4, Vector2(370, 100), BuildingCatalog.TRANSMITTER)
	assert_eq(_woke.size(), 1)
	assert_eq(director.state_of(0), DenDirector.State.POURING)
	assert_eq(_states[0], [0, true, false], "it looks awake")


func test_a_den_placed_next_to_a_building_wakes_at_once() -> void:
	var director: DenDirector = _director(1)
	director.start(5)
	director.on_building_built(1, Vector2(100, 100), BuildingCatalog.GUN)
	_place(director, 0, Vector2(120, 100))
	assert_eq(_woke.size(), 1)


func test_a_hit_wakes_a_den_with_nothing_built_near() -> void:
	var director: DenDirector = _director(2)
	director.start(5)
	_place(director, 0, Vector2(400, 100))
	_place(director, 1, Vector2(100, 400))
	director.on_hit(1 << 0) # A nest was hit: no den wakes.
	assert_eq(_woke.size(), 0)
	director.on_hit(1 << (DenDirector.FIRST_SLOT + 1))
	assert_eq(_woke.size(), 1)
	assert_eq(_woke[0][0], 1, "only the den that was hit")
	assert_eq(director.state_of(0), DenDirector.State.ASLEEP)
	director.on_hit(1 << (DenDirector.FIRST_SLOT + 1))
	assert_eq(_woke.size(), 1, "an awake den isn't woken twice")


func test_the_horde_follows_the_wave() -> void:
	var director: DenDirector = _director(1)
	director.horde_spread = 0.0
	director.start(5)
	director.set_wave(12, 3.5, 300)
	_place(director, 0, Vector2(0, 0))
	director.wake(0)
	assert_eq(_loaded[0][2], 3.5, "the wave's HP scale")
	for variant: EnemyVariant in _loaded[0][1]:
		assert_eq(variant.level, 12)
	var expected: int = 0
	for variant: EnemyVariant in director._dens[0].recipe:
		expected += maxi(roundi(director.horde_waves * 300 * variant.count / 100.0 / variant.hp_multiplier()), 1)
	assert_eq(director.left_in(0), expected)


func test_a_horde_brings_only_what_its_wave_allows() -> void:
	# User, 2026-12-17: a den woken in wave 13 has no Fast, Tough or Sappers, like the waves.
	var waves: WaveDirector = autofree(WaveDirector.new())
	waves.multipixels = true # The wave rules alone (the single-pixel rule has its own test).
	for wake_wave: int in [5, 13, 40]:
		var director: DenDirector = _director(1)
		director.waves = waves
		director.start(5)
		var wild: EnemyVariant = EnemyVariant.new(EnemyCatalog.DIGGER, 60)
		wild.element = ElementCatalog.FIRE
		wild.size += 2
		wild.affixes = EnemyVariant.FAST | EnemyVariant.TOUGH | EnemyVariant.SAPPER
		var flyer: EnemyVariant = EnemyVariant.new(EnemyCatalog.FLYER, 40)
		director._dens[0].recipe = [wild, flyer]
		director.set_wave(wake_wave, 2.0, 100)
		_place(director, 0, Vector2(0, 0))
		director.wake(0)
		var horde: Array[EnemyVariant] = director._dens[0].recipe
		if wake_wave == 5:
			assert_eq(horde[0].kind, EnemyCatalog.SWARM, "no diggers before their wave")
			assert_eq(horde[1].kind, EnemyCatalog.MULTIPIXEL, "no flyers before their wave")
			assert_eq(horde[0].element, ElementCatalog.NONE)
			assert_eq(horde[0].size, EnemyVariant.new(EnemyCatalog.SWARM).size, "no bigger bodies")
			assert_eq(horde[0].affixes, 0)
		elif wake_wave == 13:
			assert_eq(horde[0].kind, EnemyCatalog.DIGGER)
			assert_eq(horde[1].kind, EnemyCatalog.FLYER)
			assert_eq(horde[0].element, ElementCatalog.FIRE)
			assert_eq(horde[0].size, wild.size)
			assert_eq(horde[0].affixes, 0, "no Fast, Tough or Sapper in wave 13")
		else:
			assert_eq(horde[0].affixes, wild.affixes, "late on, the den's own roll")
		assert_eq(horde[0].count, 60, "shares unchanged")


func test_with_multipixels_off_a_horde_is_single_pixels() -> void:
	# User, 2026-12-22: the horde is single pixels; anything bigger is for bosses.
	var waves: WaveDirector = autofree(WaveDirector.new())
	waves.multipixels = false
	var digger: EnemyVariant = EnemyVariant.new(EnemyCatalog.DIGGER, 40)
	digger.element = ElementCatalog.FIRE
	digger.size += 2
	digger.affixes = EnemyVariant.FAST | EnemyVariant.TOUGH
	var big: EnemyVariant = EnemyVariant.new(EnemyCatalog.MULTIPIXEL, 30)
	var fast: EnemyVariant = EnemyVariant.new(EnemyCatalog.SWARM, 30)
	fast.affixes = EnemyVariant.FAST
	fast.element = ElementCatalog.FROST
	var boss: EnemyVariant = EnemyVariant.new(EnemyCatalog.MULTIPIXEL, 1)
	boss.affixes = EnemyVariant.BOSS
	boss.size = EnemyVariant.BOSS_BASE_SIZE
	var now: EnemyVariant = waves.allowed_variant(digger, 40)
	assert_true(GpuWorld.routes_to_horde(now), "a plain digger: a horde stack")
	assert_eq(waves.allowed_variant(big, 40).kind, EnemyCatalog.SWARM, "no Multipixel kind")
	var swarm: EnemyVariant = waves.allowed_variant(fast, 40)
	assert_eq([swarm.affixes, swarm.element], [EnemyVariant.FAST, ElementCatalog.FROST], "1 px swarm keep their rolls")
	var kept: EnemyVariant = waves.allowed_variant(boss, 40)
	assert_eq(kept.kind, EnemyCatalog.MULTIPIXEL, "bosses keep their kind")
	assert_gt(kept.size, EnemyVariant.new(EnemyCatalog.MULTIPIXEL).size, "and their bigger body")


func test_pouring_eases_in_to_the_max_then_empties() -> void:
	var director: DenDirector = _director(1)
	director.start(5)
	_place(director, 0, Vector2(0, 0))
	director.wake(0)
	var horde: int = director.left_in(0)
	assert_almost_eq(director.rate_at(0.0), director.start_rate, 0.001)
	assert_almost_eq(director.rate_at(1000.0), director.max_rate, 0.001)
	assert_lt(director.rate_at(director.ramp_seconds * 0.5), director.max_rate * 0.3, "slow for a good while, like a tap opening")
	director.advance(4.0)
	assert_between(_spawned.get(0, 0), 1, 4, "a trickle at first")
	for i: int in 600:
		director.advance(0.5)
	assert_eq(_spawned[0], horde, "everything came out, nothing more")
	assert_eq(director.state_of(0), DenDirector.State.EMPTY)
	assert_eq(_bosses.size(), 1, "its boss comes out last")


func test_a_fifth_den_waits_for_a_free_group() -> void:
	var director: DenDirector = _director(5)
	director.start(8)
	for index: int in 5:
		_place(director, index, Vector2(index * 100, 0))
		director.wake(index)
	assert_eq(_loaded.size(), 4, "four hordes at once")
	assert_eq(director.state_of(4), DenDirector.State.WAITING)
	director.report(1 << DenDirector.FIRST_SLOT, {})
	assert_eq(_loaded.size(), 5)
	assert_eq(_loaded[4][3], 4, "the waiting den took the freed group")
	assert_eq(_loaded[4][0], _loaded[0][0])


func test_an_empty_den_crumbles_after_its_boss_is_out() -> void:
	var director: DenDirector = _director(2)
	director.start(3)
	_place(director, 0, Vector2(10, 10))
	_place(director, 1, Vector2(300, 10))
	director.wake(0)
	director.call(&"_empty", 0)
	assert_eq(_bosses.size(), 1)
	_states.clear()
	director.advance(director.crumble_seconds * 0.5)
	assert_eq(_states.size(), 0, "the den stands while its boss climbs out")
	director.advance(director.crumble_seconds)
	assert_eq(_states, [[0, false, true]], "then it is flagged empty: the GPU crumbles it")
	director.advance(10.0)
	assert_eq(_states.size(), 1, "flagged once")
	director.report(1 << DenDirector.FIRST_SLOT, {})
	assert_eq(_destroyed.size(), 1)
	assert_eq(director.count(), 1)
	director.report(1 << 0, {})
	assert_eq(_destroyed.size(), 1, "nest bits are not dens")


func test_the_boss_is_a_share_of_its_horde_in_its_main_kind() -> void:
	var director: DenDirector = _director(1)
	director.start(3)
	director.set_wave(14, 4.0, 200)
	_place(director, 0, Vector2(10, 10))
	var den: DenDirector.Den = director._dens[0]
	var frost: EnemyVariant = EnemyVariant.new(EnemyCatalog.MULTIPIXEL, 70)
	frost.element = ElementCatalog.FROST
	frost.affixes = EnemyVariant.SAPPER | EnemyVariant.FAST
	den.recipe = [EnemyVariant.new(EnemyCatalog.SWARM, 30), frost]
	director.wake(0)
	var horde_hp: float = 0.0
	for part: int in den.recipe.size():
		horde_hp += den.left[part] * den.recipe[part].max_hp(4.0)
	director.call(&"_empty", 0)
	var boss: EnemyVariant = _bosses[0][1]
	assert_eq(boss.kind, EnemyCatalog.MULTIPIXEL, "its largest share")
	assert_eq(boss.element, ElementCatalog.FROST)
	assert_true(boss.has(EnemyVariant.BOSS) and boss.has(EnemyVariant.FAST))
	assert_false(boss.has(EnemyVariant.SAPPER), "a boss never blows itself up")
	assert_eq(boss.level, 14)
	assert_almost_eq(boss.max_hp(_bosses[0][2]), director.boss_share * horde_hp, horde_hp * 0.001)
	assert_eq(boss.essence, maxi(roundi(director.boss_essence * den.horde_roll), 1))
	assert_eq(boss.display_name(), "Fast Frost Den Boss")
