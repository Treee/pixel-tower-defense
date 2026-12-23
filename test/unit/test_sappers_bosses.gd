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


func test_a_boss_comes_every_ten_waves_and_grows() -> void:
	assert_null(_boss_of(9))
	var first: EnemyVariant = _boss_of(10)
	assert_not_null(first, "W10 brings a boss")
	assert_eq(first.count, 1)
	assert_eq(first.size, 9)
	assert_eq(_boss_of(20).size, 11, "+2 px per boss")
	assert_null(_boss_of(15))


func test_a_boss_is_huge_but_its_core_hit_is_capped() -> void:
	var boss: EnemyVariant = _boss_of(10)
	var plain: EnemyVariant = EnemyVariant.new(EnemyCatalog.MULTIPIXEL)
	assert_gt(boss.max_hp(1.0), plain.max_hp(1.0) * 50.0, "(9 / 2)^2 x BOSS_HP")
	assert_lt(boss.speed(), plain.speed() * 0.5)
	assert_eq(boss.core_damage(), EnemyVariant.BOSS_CORE_DAMAGE)
	assert_almost_eq(boss.bite(4.0), EnemyVariant.BOSS_CRUSH * 2.0, 0.001, "crush grows with the square root of HP scale")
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
	assert_eq(_boss_of(20).essence, _director.boss_essence + _director.boss_essence_growth)
	assert_ne(first.gpu_flags() & 128, 0, "VF_ESSENCE: the GPU spills its shards")
	assert_string_contains(first.label(), "1 Boss")
	assert_false(first.label().contains("Den"), "a wave boss isn't named a den boss")
	assert_string_contains(first.description(), "essence")
