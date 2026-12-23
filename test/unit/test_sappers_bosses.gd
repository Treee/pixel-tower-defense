extends GutTest
## Sappers (an affix that sends ground enemies at buildings) and bosses (one huge enemy every
## few waves that crushes through rock and buildings).

var _director: WaveDirector


func before_each() -> void:
	_director = autofree(WaveDirector.new())


func _boss_of(number: int) -> EnemyVariant:
	for variant: EnemyVariant in _director.plan_for(number).variants:
		if variant.has(EnemyVariant.BOSS):
			return variant
	return null


func test_the_boss_ladder_brings_medium_bosses_and_a_big_one_every_25_waves() -> void:
	# User, 2026-12-22: medium bosses every 5 waves from W10, a big boss every 25 instead.
	assert_null(_boss_of(5))
	assert_null(_boss_of(9))
	assert_null(_boss_of(12))
	for number: int in [10, 15, 20, 30, 35]:
		var medium: EnemyVariant = _boss_of(number)
		assert_not_null(medium, "W%d brings a medium boss" % number)
		assert_false(medium.big, "W%d's boss is a medium one" % number)
		assert_eq(medium.count, 1)
	assert_true(_boss_of(25).big, "W25 brings the first big boss")
	assert_true(_boss_of(50).big, "W50 too")
	assert_eq(_boss_of(10).size, _director.boss_size)
	assert_eq(_boss_of(20).size, _director.boss_size + _director.boss_growth, "medium bosses grow every 10 waves")
	assert_eq(_boss_of(50).size, _director.big_boss_size + _director.big_boss_growth, "each big boss grows")
	assert_string_contains(_boss_of(25).label(), "1 Big Boss")


func test_bosses_walk_slowly_at_their_set_speeds() -> void:
	# User, 2026-12-22: slow bosses down, so they spend longer under fire.
	assert_almost_eq(_boss_of(10).speed(), _director.boss_speed, 0.001)
	assert_almost_eq(_boss_of(40).speed(), _director.boss_speed, 0.001, "growing doesn't change it")
	assert_almost_eq(_boss_of(25).speed(), _director.big_boss_speed, 0.001)


func test_boss_hp_follows_the_expected_power_curve_not_the_wave() -> void:
	# User, 2026-12-22: bosses test the player's power on a fixed curve.
	assert_almost_eq(_director.expected_dps(10), 180.0, 0.01, "a curve point")
	assert_almost_eq(_director.expected_dps(25), 1500.0, 0.01)
	var between: float = _director.expected_dps(17)
	assert_true(between > 180.0 and between < 1500.0, "grows between the points: %f" % between)
	assert_gt(_director.expected_dps(60), 6400.0, "keeps growing past the last point")
	assert_almost_eq(_boss_of(10).max_hp(3.0), _director.boss_seconds * 180.0, 0.01,
		"HP is seconds of expected DPS, whatever the HP scale")
	assert_almost_eq(_boss_of(25).max_hp(1.0), _director.big_boss_seconds * 1500.0, 0.01)
	assert_gt(_boss_of(25).max_hp(1.0), _boss_of(30).max_hp(1.0), "a big boss outweighs the next medium one")


func test_a_boss_is_huge_but_its_core_hit_is_capped() -> void:
	var boss: EnemyVariant = _boss_of(10)
	var plain: EnemyVariant = EnemyVariant.new(EnemyCatalog.MULTIPIXEL)
	assert_gt(boss.max_hp(1.0), plain.max_hp(1.0) * 50.0, "far tougher than a multipixel")
	assert_lt(boss.speed(), plain.speed() * 0.5)
	assert_eq(boss.core_damage(), EnemyVariant.BOSS_CORE_DAMAGE)
	assert_almost_eq(boss.bite(4.0), EnemyVariant.BOSS_CRUSH * 2.0 * boss.size / EnemyVariant.BOSS_BASE_SIZE, 0.001,
		"crush grows with the square root of HP scale and with size")
	assert_string_contains(boss.label(), "1 Boss")


func test_sappers_roll_late_and_never_fly() -> void:
	var sappers: int = 0
	for number: int in range(1, 41):
		for variant: EnemyVariant in _director.plan_for(number).variants:
			if variant.has(EnemyVariant.SAPPER):
				sappers += 1
				assert_gte(number, _director.sapper_from_wave, "none before sapper_from_wave")
				assert_ne(variant.kind, EnemyCatalog.FLYER, "flyers never sap")
	assert_gt(sappers, 0, "some sappers by W40")


func test_the_gpu_variant_carries_sapper_and_boss_flags() -> void:
	var variant: EnemyVariant = EnemyVariant.new(EnemyCatalog.SWARM)
	variant.affixes = EnemyVariant.SAPPER
	assert_eq(GpuWorld._variant_bytes(variant, 1.0).decode_u32(12) >> 16, 1)
	variant.affixes = EnemyVariant.BOSS | EnemyVariant.SAPPER
	assert_eq(GpuWorld._variant_bytes(variant, 1.0).decode_u32(12) >> 16, 3)
	assert_string_contains(variant.description(), "Sapper")


func test_a_wave_boss_carries_essence_and_more_each_boss() -> void:
	# User, 2026-12-22: bosses give essence (Core repair's only currency).
	var first: EnemyVariant = _boss_of(10)
	assert_eq(first.essence, _director.boss_essence)
	assert_eq(_boss_of(15).essence, _director.boss_essence + _director.boss_essence_growth, "+growth each medium boss")
	assert_eq(_boss_of(25).essence, _director.big_boss_essence, "a big boss pays its own amount")
	assert_ne(first.gpu_flags() & 128, 0, "VF_ESSENCE: the GPU spills its shards")
	assert_string_contains(first.label(), "1 Boss")
	assert_false(first.label().contains("Den"), "a wave boss isn't named a den boss")
	assert_string_contains(first.description(), "essence")
