extends GutTest
## Fire refinery auras (user, 2026-12-21; roster step 3): a built, connected refinery with fuel
## gives turrets within BuildingCatalog.REFINERY_AURA Fire and tops their element charges up,
## paying one fuel per build power's worth of the turret's shots.

const CORE_AT: Vector2 = Vector2(64, 64)

var _state: RunState
var _buildings: Buildings


func before_each() -> void:
	_state = autofree(RunState.new())
	_state.reset()
	_buildings = autofree(Buildings.new())
	_buildings.setup(_state, CORE_AT, 4.0)


# A finished building of [param kind] at [param offset] from the core.
func _built(offset: Vector2, kind: int) -> int:
	var slot: int = _buildings.place(CORE_AT + offset, kind)
	assert_ne(slot, BuildingLayout.NO_BUILDING, "fits at %s" % offset)
	_buildings._deliver_power(slot, BuildingCatalog.COSTS[kind])
	return slot


# A refinery holding [param fuel], as if the network had filled it.
func _refinery(offset: Vector2, fuel: float) -> int:
	var slot: int = _built(offset, BuildingCatalog.REFINERY)
	_buildings._ammo[slot] = fuel
	return slot


# A readback with no element charges anywhere.
func _no_charges() -> PackedFloat32Array:
	var shots: PackedFloat32Array = PackedFloat32Array()
	shots.resize(32)
	return shots


func test_a_turret_in_the_aura_gets_fire_and_charges() -> void:
	var refinery: int = _refinery(Vector2(10, 0), 10.0)
	var gun: int = _built(Vector2(10, 8), BuildingCatalog.GUN)
	watch_signals(_buildings)
	_buildings.set_element_shots(_no_charges())
	assert_signal_emitted_with_parameters(_buildings, "element_changed", [gun, ElementCatalog.FIRE])
	var per_power: float = _buildings.shots_per_power(BuildingCatalog.GUN)
	var reserve: float = _buildings.element_reserve_power * per_power
	assert_signal_emitted_with_parameters(_buildings, "element_delivered", [gun, reserve])
	assert_almost_eq(_buildings._ammo[refinery], 10.0 - _buildings.element_reserve_power, 0.001,
		"the refinery paid one fuel per build power of shots")
	assert_signal_emitted_with_parameters(_buildings, "ammo_delivered",
		[refinery, -_buildings.element_reserve_power, 0.0])


func test_a_turret_out_of_the_aura_gets_nothing() -> void:
	var refinery: int = _refinery(Vector2(10, 0), 10.0)
	_built(Vector2(10, BuildingCatalog.REFINERY_AURA + 4.0), BuildingCatalog.GUN)
	watch_signals(_buildings)
	_buildings.set_element_shots(_no_charges())
	assert_signal_not_emitted(_buildings, "element_changed")
	assert_signal_not_emitted(_buildings, "element_delivered")
	assert_almost_eq(_buildings._ammo[refinery], 10.0, 0.001)


func test_a_charged_turret_is_not_topped_up() -> void:
	_refinery(Vector2(10, 0), 10.0)
	var gun: int = _built(Vector2(10, 8), BuildingCatalog.GUN)
	var shots: PackedFloat32Array = _no_charges()
	shots[gun] = _buildings.element_reserve_power * _buildings.shots_per_power(BuildingCatalog.GUN) * 0.6
	watch_signals(_buildings)
	_buildings.set_element_shots(shots)
	assert_signal_not_emitted(_buildings, "element_delivered", "above half its reserve")


func test_fuel_limits_the_charges() -> void:
	var refinery: int = _refinery(Vector2(10, 0), 0.5)
	var gun: int = _built(Vector2(10, 8), BuildingCatalog.GUN)
	watch_signals(_buildings)
	_buildings.set_element_shots(_no_charges())
	assert_signal_emitted_with_parameters(_buildings, "element_delivered",
		[gun, 0.5 * _buildings.shots_per_power(BuildingCatalog.GUN)])
	assert_almost_eq(_buildings._ammo[refinery], 0.0, 0.001, "the tank is empty")


func test_an_empty_refinery_still_gives_its_element_but_no_charges() -> void:
	_refinery(Vector2(10, 0), 0.0)
	var gun: int = _built(Vector2(10, 8), BuildingCatalog.GUN)
	watch_signals(_buildings)
	_buildings.set_element_shots(_no_charges())
	assert_signal_emitted(_buildings, "element_changed")
	assert_signal_not_emitted(_buildings, "element_delivered", "no fuel: plain shots")


func test_a_refinery_asks_the_network_for_fuel() -> void:
	var refinery: int = _built(Vector2(10, 0), BuildingCatalog.REFINERY)
	_buildings._update_ammo_requests()
	assert_true(_buildings._ammo_since.has(refinery), "an empty tank wants fuel")
	assert_eq(_buildings.magazine_of(BuildingCatalog.REFINERY), BuildingCatalog.MAGAZINES[BuildingCatalog.REFINERY])


func test_a_new_refinery_makes_fire_and_the_player_can_change_it() -> void:
	var refinery: int = _refinery(Vector2(10, 0), 10.0)
	assert_eq(_buildings.element_of(refinery), ElementCatalog.FIRE)
	assert_true(_buildings.set_refinery_element(refinery, ElementCatalog.FROST))
	assert_eq(_buildings.element_of(refinery), ElementCatalog.FROST)
	assert_false(_buildings.set_refinery_element(refinery, ElementCatalog.FROST), "no change")
	assert_false(_buildings.set_refinery_element(refinery, ElementCatalog.NONE), "plain is no ammo")
	assert_eq(_buildings.info(refinery).element, ElementCatalog.FROST)


func test_only_refineries_take_an_element() -> void:
	var gun: int = _built(Vector2(10, 8), BuildingCatalog.GUN)
	assert_false(_buildings.set_refinery_element(gun, ElementCatalog.ACID))


func test_turrets_follow_the_refinerys_element() -> void:
	var refinery: int = _refinery(Vector2(10, 0), 10.0)
	var gun: int = _built(Vector2(10, 8), BuildingCatalog.GUN)
	_buildings.set_element_shots(_no_charges())
	_buildings.set_refinery_element(refinery, ElementCatalog.POISON)
	watch_signals(_buildings)
	_buildings.set_element_shots(_no_charges())
	assert_signal_emitted_with_parameters(_buildings, "element_changed", [gun, ElementCatalog.POISON])


func test_the_nearest_refinery_decides_and_feeds() -> void:
	var near: int = _refinery(Vector2(10, 4), 10.0)
	var far: int = _refinery(Vector2(10, -6), 10.0)
	_buildings.set_refinery_element(near, ElementCatalog.ACID)
	var gun: int = _built(Vector2(10, 9), BuildingCatalog.GUN)
	watch_signals(_buildings)
	_buildings.set_element_shots(_no_charges())
	assert_signal_emitted_with_parameters(_buildings, "element_changed", [gun, ElementCatalog.ACID])
	assert_almost_eq(_buildings._ammo[far], 10.0, 0.001, "the Fire refinery doesn't feed an Acid turret")
	assert_lt(_buildings._ammo[near], 10.0)


func test_selling_a_refinery_forgets_its_element() -> void:
	var refinery: int = _refinery(Vector2(10, 0), 10.0)
	_buildings.set_refinery_element(refinery, ElementCatalog.ACID)
	_buildings.sell(refinery)
	assert_false(_buildings._refinery_element.has(refinery))
