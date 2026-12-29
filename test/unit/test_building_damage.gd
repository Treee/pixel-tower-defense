extends GutTest
## Enemies wearing buildings down: repairs by build power, wrecked buildings becoming ruins that
## charge their placement rubble again and keep their XP.

const AT: Vector2 = Vector2(76, 64)

var _state: RunState
var _buildings: Buildings


func before_each() -> void:
	_state = autofree(RunState.new())
	_state.reset()
	_buildings = autofree(Buildings.new())
	_buildings.setup(_state, Vector2(64, 64), 4.0)


# A bought, built gun (placement rubble paid).
func _built_gun() -> int:
	var slot: int = _buildings.buy(AT, BuildingCatalog.GUN)
	_buildings.debug_complete(slot)
	return slot


# Whether [param slot] is a blueprint the grid works on (paid, not built).
func _waits_for_power(slot: int) -> bool:
	return _buildings._build_since.has(slot) and not _buildings._unpaid.has(slot)


# A readback where [param slot] has taken [param wear] damage (and holds [param xp]).
func _levels(slot: int, wear: float, xp: float = 0.0) -> PackedVector4Array:
	var levels: PackedVector4Array = PackedVector4Array()
	levels.resize(slot + 1)
	levels[slot] = Vector4(0.0, 0.0, xp, wear)
	return levels


func test_a_relay_in_reach_repairs_a_damaged_building() -> void:
	var slot: int = _built_gun()
	_buildings.set_ammo_levels(_levels(slot, 12.0))
	watch_signals(_buildings)
	_buildings._process(0.1) # One step: its own rate and the core's go into the repair.
	assert_almost_eq(_buildings.hp_of(slot), BuildingCatalog.HP[BuildingCatalog.GUN] - 12.0
		+ (_buildings.site_build_rate + _buildings.core_build_rate) * 0.1 * _buildings.repair_per_power, 0.01)
	assert_signal_emitted(_buildings, "repaired")
	assert_eq(_buildings.network_stats()["waiting"][0], 1, "still waiting for the rest")


func test_a_damaged_transmitter_heals() -> void:
	# A relay was never picked itself, so damaged transmitters never healed (fixed 2026-12-22).
	var relay: int = _buildings.buy(Vector2(84, 64), BuildingCatalog.TRANSMITTER)
	_buildings.debug_complete(relay)
	_buildings.set_ammo_levels(_levels(relay, 12.0))
	var full: float = BuildingCatalog.HP[BuildingCatalog.TRANSMITTER]
	assert_almost_eq(_buildings.hp_of(relay), full - 12.0, 0.001)
	for i: int in 60:
		_buildings._process(0.05)
	assert_almost_eq(_buildings.hp_of(relay), full, 0.001, "the core in reach repaired it")


func test_a_wrecked_building_becomes_a_ruin_and_pays_again() -> void:
	var slot: int = _built_gun()
	var before: int = _state.amount_of(ResourceCatalog.RUBBLE)
	watch_signals(_buildings)
	_buildings.set_ammo_levels(_levels(slot, BuildingCatalog.HP[BuildingCatalog.GUN], 160.0))
	assert_false(_buildings.layout.is_built(slot), "back to a blueprint")
	assert_eq(_buildings.layout.progress_of(slot), 0)
	assert_true(_buildings.is_ruin(slot))
	assert_signal_emitted_with_parameters(_buildings, "building_removed", [slot])
	assert_signal_emitted_with_parameters(_buildings, "building_ruined", [slot])
	assert_eq(_state.amount_of(ResourceCatalog.RUBBLE), before - BuildingCatalog.RUBBLE_COSTS[BuildingCatalog.GUN])
	assert_true(_waits_for_power(slot), "rebuilds like a blueprint")


func test_a_rebuilt_ruin_keeps_its_xp() -> void:
	var slot: int = _built_gun()
	_buildings.set_ammo_levels(_levels(slot, 0.0, 160.0))
	_buildings.set_ammo_levels(_levels(slot, BuildingCatalog.HP[BuildingCatalog.GUN], 160.0))
	_buildings.debug_complete(slot)
	assert_true(_buildings.layout.is_built(slot))
	assert_false(_buildings.is_ruin(slot))
	assert_eq(_buildings.level_of(slot), 2, "160 XP kept")
	assert_almost_eq(_buildings.hp_of(slot), BuildingCatalog.HP[BuildingCatalog.GUN], 0.001, "rebuilt whole")


func test_an_unpaid_ruin_waits_for_rubble() -> void:
	var slot: int = _built_gun()
	_state.spend(_state.amount_of(ResourceCatalog.RUBBLE), ResourceCatalog.RUBBLE, "Test")
	_buildings.set_ammo_levels(_levels(slot, 999.0))
	assert_false(_waits_for_power(slot), "not built until paid")
	assert_eq(_buildings.refund_of(slot), 0, "nothing to refund yet")
	_state.add(ResourceCatalog.RUBBLE, 50, "Test")
	_buildings._pay_ruins()
	assert_true(_waits_for_power(slot))
	assert_eq(_state.amount_of(ResourceCatalog.RUBBLE), 50 - BuildingCatalog.RUBBLE_COSTS[BuildingCatalog.GUN])


func test_bigger_and_later_enemies_bite_harder() -> void:
	var plain: EnemyVariant = EnemyVariant.new(EnemyCatalog.MULTIPIXEL)
	assert_almost_eq(plain.bite(1.0), EnemyCatalog.BITE[EnemyCatalog.MULTIPIXEL], 0.0001)
	assert_almost_eq(plain.bite(4.0), EnemyCatalog.BITE[EnemyCatalog.MULTIPIXEL] * 2.0, 0.0001, "square root of HP scale")
	var big: EnemyVariant = EnemyVariant.new(EnemyCatalog.MULTIPIXEL)
	big.size = 4
	assert_almost_eq(big.bite(1.0), EnemyCatalog.BITE[EnemyCatalog.MULTIPIXEL] * 4.0, 0.0001, "by body area")
	assert_eq(EnemyVariant.new(EnemyCatalog.FLYER).bite(9.0), 0.0, "flyers don't bite")


func test_the_gpu_variant_carries_its_element_and_waves_scale_hazards() -> void:
	var acid: EnemyVariant = EnemyVariant.new(EnemyCatalog.MULTIPIXEL)
	acid.element = ElementCatalog.ACID
	acid.size = 3
	var packed: int = GpuWorld._variant_bytes(acid, 1.0).decode_u32(12)
	assert_eq(packed & 0xFF, 3, "body size in the low byte")
	assert_eq((packed >> 8) & 0xFF, ElementCatalog.ACID, "element in the next byte")
	var world: GpuWorld = GpuWorld.new()
	world.set_variants([acid] as Array[EnemyVariant], 4.0, 1)
	assert_almost_eq(world.hazard_scale, 2.0, 0.0001, "square root of HP scale, like bites")
	world.free()


func _built(at: Vector2, kind: int) -> int:
	var slot: int = _buildings.buy(at, kind)
	_buildings.debug_complete(slot)
	return slot


# A readback where [param slot] stays dark (EMP) for [param seconds].
func _dark(slot: int, seconds: float) -> PackedFloat32Array:
	var dark: PackedFloat32Array = PackedFloat32Array()
	dark.resize(slot + 1)
	dark[slot] = seconds
	return dark


func test_an_emp_stops_a_transmitters_help_until_it_wears_off() -> void:
	var slot: int = _built(Vector2(84, 64), BuildingCatalog.TRANSMITTER)
	var gun: int = _built(Vector2(104, 64), BuildingCatalog.GUN) # Only the transmitter reaches it.
	var at: Vector2 = _buildings.layout.position_of(gun)
	assert_gt(_buildings.build_rate_at(at), _buildings.site_rate(), "a working transmitter helps")
	_buildings.set_dark(_dark(slot, 3.0))
	assert_true(_buildings.is_dark(slot))
	assert_eq(_buildings.build_rate_at(at), _buildings.site_rate(), "a dark one doesn't")
	assert_true(_buildings.has_power(gun), "but the gun keeps its power")
	assert_string_contains(_buildings.info(slot).status(), "Dark (EMP)")
	_buildings._clock += 3.1
	assert_false(_buildings.is_dark(slot))
	assert_gt(_buildings.build_rate_at(at), _buildings.site_rate(), "it helps again once the EMP wears off")


func test_a_dark_generator_stops_sending() -> void:
	_state.add(ResourceCatalog.RUBBLE, 500, "Test")
	var slot: int = _built(AT, BuildingCatalog.GENERATOR)
	assert_eq(_buildings.generator_count(), 1)
	_buildings.set_dark(_dark(slot, 2.0))
	assert_eq(_buildings.generator_count(), 0, "a dark generator neither makes nor sends power")


func test_a_wrecked_transmitter_stops_helping_and_its_rebuild_restores_it() -> void:
	var slot: int = _built(Vector2(84, 64), BuildingCatalog.TRANSMITTER)
	var gun: int = _built(Vector2(104, 64), BuildingCatalog.GUN) # Only the transmitter reaches it.
	var at: Vector2 = _buildings.layout.position_of(gun)
	_buildings.ruin(slot)
	assert_eq(_buildings.build_rate_at(at), _buildings.site_rate(), "the ruin helps nothing")
	assert_eq(_buildings.problem_of(gun), -1, "the gun works on")
	_buildings.debug_complete(slot)
	assert_gt(_buildings.build_rate_at(at), _buildings.site_rate(), "rebuilt, it helps again")
	assert_eq(_buildings.problem_of(gun), -1)
