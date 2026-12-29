extends GutTest
## The power grid (DESIGN.md "Power grid", 2026-12-23): one pool everything with power draws
## from (ammo, then repair, then construction), local build rates (the core and each transmitter
## add to what is in their reach, every site builds itself), dark transmitters, transmitter levels, stores
## going home, overdrive and placement costs.

const CORE_AT: Vector2 = Vector2(64, 64)

var state: RunState
var buildings: Buildings


func before_each() -> void:
	state = autofree(RunState.new())
	state.reset()
	buildings = autofree(Buildings.new())
	buildings.setup(state, CORE_AT, 4.0)


func _run(seconds: float) -> void:
	for i: int in roundi(seconds / 0.05):
		buildings._process(0.05)


# A building of [param kind] at [param offset] from the core, built at once.
func _built(offset: Vector2, kind: int) -> int:
	var slot: int = buildings.place(CORE_AT + offset, kind)
	buildings.debug_complete(slot)
	return slot


# A built gun with an empty magazine.
func _empty_gun(offset: Vector2) -> int:
	var gun: int = _built(offset, BuildingCatalog.GUN)
	buildings._ammo[gun] = 0.0
	return gun


# A readback in which [param slot] holds [param level] (ammo or rubble, ore, XP, wear), as
# GpuWorld sends it; the other slots keep what they hold.
func _read_level(slot: int, level: Vector4) -> void:
	var levels: PackedVector4Array = PackedVector4Array()
	for other: int in buildings.layout.slot_end():
		var held: Vector2 = buildings._store.get(other, Vector2(buildings._ammo.get(other, 0.0), 0.0))
		levels.append(Vector4(held.x, held.y, buildings._xp.get(other, 0.0), buildings._wear.get(other, 0.0)))
	levels[slot] = level
	buildings.set_ammo_levels(levels)


func _empty_pool() -> void:
	state.spend(state.amount_of(ResourceCatalog.POWER), ResourceCatalog.POWER)


func test_turrets_refill_from_the_pool_and_production_refills_it() -> void:
	var full: int = state.capacity_of(ResourceCatalog.POWER)
	var rubble: int = state.amount_of(ResourceCatalog.RUBBLE)
	var gun: int = _empty_gun(Vector2(12, 0))
	watch_signals(state)
	_run(10.0)
	assert_almost_eq(buildings._ammo[gun], buildings.magazine_of(BuildingCatalog.GUN), 0.01, "a full magazine")
	assert_signal_emitted(state, "resource_flowed", "the refill is booked as ammo")
	assert_eq(state.amount_of(ResourceCatalog.POWER), full, "production refilled the pool")
	assert_eq(state.amount_of(ResourceCatalog.RUBBLE), rubble, "build power is free: no rubble burned")


func test_a_turret_refills_at_the_refill_rate() -> void:
	var gun: int = _empty_gun(Vector2(12, 0))
	_run(1.0)
	var expected: float = buildings.refill_rate * buildings.shots_per_power(BuildingCatalog.GUN)
	assert_almost_eq(buildings._ammo[gun], expected, expected * 0.15, "refill_rate build power a second, as shots")


func test_ammo_efficiency_gives_more_shots_per_build_power() -> void:
	var base: float = buildings.shots_per_power(BuildingCatalog.GUN)
	assert_almost_eq(base, 5.0, 0.001, "a gun gets 5 shots per build power at the start")
	buildings.apply_upgrade(UpgradeCatalog.AMMO_EFFICIENCY, 10)
	assert_almost_eq(buildings.shots_per_power(BuildingCatalog.GUN), base * 2.5, 0.001)
	assert_almost_eq(buildings.shots_per_power(BuildingCatalog.MORTAR), 0.5 * 2.5, 0.001)


func test_a_short_pool_serves_ammo_before_construction() -> void:
	# Six empty guns want 6 x refill_rate (12/s); the pool gets one point a second.
	var guns: Array[int] = []
	for i: int in 6:
		guns.append(_empty_gun(Vector2(12, -15 + i * 6)))
	var rail: int = buildings.place(CORE_AT + Vector2(-12, 0), BuildingCatalog.RAIL)
	_empty_pool()
	buildings.core_power_rate = 1.0
	_run(2.0)
	var shots: float = 0.0
	for gun: int in guns:
		shots += buildings._ammo[gun]
	assert_gt(shots, 0.0, "the guns got the trickle")
	assert_eq(buildings.layout.progress_of(rail), 0, "construction waited")


func test_a_relay_repairs_before_it_builds() -> void:
	var gun: int = _built(Vector2(12, 0), BuildingCatalog.GUN)
	_read_level(gun, Vector4(0.0, 0.0, 0.0, 20.0))
	var rail: int = buildings.place(CORE_AT + Vector2(-12, 0), BuildingCatalog.RAIL)
	buildings._process(0.1) # One step: each site puts in its own rate, the core only repairs.
	var own: float = buildings.site_build_rate * 0.1
	assert_almost_eq(buildings._wear[gun], 20.0 - (own + buildings.core_build_rate * 0.1) * buildings.repair_per_power, 0.01,
		"the core's share all went into the repair")
	assert_eq(buildings.layout.progress_of(rail), 0)
	assert_almost_eq(buildings._build_carry.get(rail, 0.0), own, 0.001, "the blueprint got only its own rate")


func test_transmitter_blueprints_are_built_before_others() -> void:
	var rails: Array[int] = []
	for i: int in 2:
		rails.append(buildings.place(CORE_AT + Vector2(-12, -6 + i * 12), BuildingCatalog.RAIL))
	var relay: int = buildings.place(CORE_AT + Vector2(14, 0), BuildingCatalog.TRANSMITTER)
	buildings._process(0.1)
	assert_eq(buildings.layout.progress_of(relay), 1, "the newest blueprint, a transmitter, got the step's build power")
	for slot: int in rails:
		assert_eq(buildings.layout.progress_of(slot), 0, "the older rail blueprints waited")


func test_the_core_and_transmitters_add_their_rate_in_their_reach() -> void:
	_built(Vector2(20, 0), BuildingCatalog.TRANSMITTER)
	var far: int = buildings.place(CORE_AT + Vector2(44, 0), BuildingCatalog.RAIL) # Only the transmitter reaches it.
	var near: int = buildings.place(CORE_AT + Vector2(-12, 0), BuildingCatalog.RAIL) # Only the core reaches it.
	_run(1.0)
	assert_almost_eq(buildings.layout.progress_of(far), roundi(buildings.site_build_rate + buildings.transmitter_build_rate), 1,
		"its own rate and the transmitter's")
	assert_almost_eq(buildings.layout.progress_of(near), roundi(buildings.site_build_rate + buildings.core_build_rate), 1,
		"its own rate and the core's: far out is as fast as home")


func test_more_transmitters_build_faster() -> void:
	_built(Vector2(20, 0), BuildingCatalog.TRANSMITTER)
	var rail: int = buildings.place(CORE_AT + Vector2(44, 0), BuildingCatalog.RAIL)
	var at: Vector2 = CORE_AT + Vector2(44, 0)
	assert_almost_eq(buildings.build_rate_at(at), buildings.site_build_rate + buildings.transmitter_build_rate, 0.001)
	_run(0.4)
	var alone: int = buildings.layout.progress_of(rail)
	_built(Vector2(24, 8), BuildingCatalog.TRANSMITTER)
	assert_almost_eq(buildings.build_rate_at(at), buildings.site_build_rate + buildings.transmitter_build_rate * 2.0, 0.001)
	_run(0.4)
	assert_almost_eq(buildings.layout.progress_of(rail) - alone, 10, 1, "two transmitters in reach add up")


func test_a_relay_splits_its_rate_evenly() -> void:
	var first: int = buildings.place(CORE_AT + Vector2(-12, -6), BuildingCatalog.RAIL)
	var second: int = buildings.place(CORE_AT + Vector2(-12, 6), BuildingCatalog.RAIL)
	_run(1.0)
	var half: int = roundi(buildings.site_build_rate + buildings.core_build_rate * 0.5)
	assert_almost_eq(buildings.layout.progress_of(first), half, 1)
	assert_almost_eq(buildings.layout.progress_of(second), half, 1)


# Remote build power (user, 2026-12-28): transmitters only speed things up.
func test_buildings_out_of_every_reach_build_repair_and_refill_on_their_own() -> void:
	var lone: int = buildings.place(CORE_AT + Vector2(60, 0), BuildingCatalog.RAIL)
	var gun: int = _empty_gun(Vector2(60, 12))
	var hurt: int = _built(Vector2(60, -12), BuildingCatalog.GUN)
	_read_level(hurt, Vector4(0.0, 0.0, 0.0, 20.0))
	_run(1.0)
	assert_almost_eq(buildings.layout.progress_of(lone), roundi(buildings.site_build_rate), 1, "it builds itself")
	assert_lt(buildings._wear[hurt], 20.0, "it repairs itself")
	assert_gt(buildings._ammo[gun], 0.0, "it refills from the pool")
	assert_eq(buildings.problem_of(gun), -1)


# Dark seconds for [param slots], as GpuWorld reads them.
func _darken(slots: Array[int], seconds: float) -> void:
	var dark: PackedFloat32Array = PackedFloat32Array()
	dark.resize(buildings.layout.slots().max() + 1)
	for slot: int in slots:
		dark[slot] = seconds
	buildings.set_dark(dark)


func test_a_dark_transmitter_only_slows_the_work_near_it() -> void:
	var relay: int = _built(Vector2(20, 0), BuildingCatalog.TRANSMITTER)
	var rail: int = buildings.place(CORE_AT + Vector2(44, 0), BuildingCatalog.RAIL)
	var gun: int = _empty_gun(Vector2(44, 12))
	_darken([relay], 10.0)
	_run(1.0)
	assert_gt(buildings._ammo[gun], 0.0, "the gun near it still refills")
	assert_almost_eq(buildings.layout.progress_of(rail), roundi(buildings.site_build_rate), 1, "the blueprint has only its own rate")
	_darken([gun], 10.0)
	_read_level(gun, Vector4.ZERO)
	_run(1.0)
	assert_eq(buildings._ammo[gun], 0.0, "a dark gun gets nothing")
	assert_false(buildings.has_power(gun))


func test_transmitters_level_up_from_building() -> void:
	var relay: int = _built(Vector2(20, 0), BuildingCatalog.TRANSMITTER)
	buildings.place(CORE_AT + Vector2(44, 0), BuildingCatalog.RAIL)
	_run(2.0)
	assert_gt(buildings._xp.get(relay, 0.0), 0.0, "build power it put in earns it XP")
	var base: float = buildings.build_rate_of(relay)
	buildings._xp[relay] = RelayLevels.xp_for(2)
	assert_eq(buildings.level_of(relay), 2)
	assert_almost_eq(buildings.build_rate_of(relay), base * (1.0 + 2.0 * buildings.transmitter_level_bonus), 0.001)
	assert_eq(buildings.info(relay).level, 2)


func test_stores_go_home_at_once_with_power_and_wait_without() -> void:
	var relay: int = _built(Vector2(20, 0), BuildingCatalog.TRANSMITTER)
	var rubble: int = state.amount_of(ResourceCatalog.RUBBLE)
	var ore: int = state.amount_of(ResourceCatalog.ORE)
	_read_level(relay, Vector4(12.5, 3.0, 0.0, 0.0))
	buildings._process(0.1)
	assert_eq(buildings._store[relay], Vector2(0.5, 0.0), "whole units went, the fraction stays")
	assert_eq(state.amount_of(ResourceCatalog.RUBBLE), rubble + 12)
	assert_eq(state.amount_of(ResourceCatalog.ORE), ore + 3)
	_read_level(relay, Vector4(8.0, 0.0, 0.0, 0.0))
	_darken([relay], 10.0)
	buildings._process(0.1)
	assert_eq(buildings._store[relay], Vector2(8.0, 0.0), "dark: it keeps what it holds")


# Supply visits only what needs something (100k buildings, 2026-12-28).
func test_a_full_turret_is_refilled_once_a_read_shows_it_fired() -> void:
	var gun: int = _empty_gun(Vector2(12, 0))
	var full: float = buildings.magazine_of(BuildingCatalog.GUN)
	_run(10.0)
	assert_true(buildings._hungry.is_empty(), "a full gun is left alone")
	_read_level(gun, Vector4(full - 5.0, 0.0, 0.0, 0.0))
	_run(3.0)
	assert_almost_eq(buildings._ammo[gun], full, 1.0, "it fired, so it refills")


func test_a_slow_sweep_reaches_every_building_and_keeps_what_was_sent() -> void:
	var guns: Array[int] = []
	for i: int in 200:
		guns.append(_built(Vector2(20 + (i % 20) * 6, floori(i / 20.0) * 6), BuildingCatalog.GUN))
	_empty_pool()
	buildings.core_power_rate = 0.0
	buildings.level_sweep_ms = 0.0 # One slice (64 buildings) a call.
	var levels: PackedVector4Array = PackedVector4Array()
	levels.resize(buildings.layout.slot_end())
	levels.fill(Vector4(7.0, 0.0, 0.0, 0.0))
	buildings.set_ammo_levels(levels)
	var last: int = guns[-1]
	assert_eq(buildings._ammo[last], 0.0, "not its turn yet")
	state.add(ResourceCatalog.POWER, 500, "Test")
	buildings._refill(0.1, 500.0) # Sent before the sweep gets to it.
	var sent: float = buildings._ammo[last]
	assert_gt(sent, 0.0)
	for i: int in 5:
		buildings._sweep_levels(0)
	assert_almost_eq(buildings._ammo[last], 7.0 + sent, 0.01, "the read plus the refill sent since")
	assert_almost_eq(buildings._ammo[guns[0]], 7.0 + sent, 0.01, "read before the refill: the same")


func test_generators_are_counted_as_they_come_and_go() -> void:
	var base: float = buildings.power_rate()
	var first: int = _built(Vector2(12, 0), BuildingCatalog.GENERATOR)
	var second: int = _built(Vector2(-12, 0), BuildingCatalog.GENERATOR)
	buildings.place(CORE_AT + Vector2(0, 12), BuildingCatalog.GENERATOR)
	assert_eq(buildings.generator_count(), 2, "the blueprint makes nothing yet")
	assert_almost_eq(buildings.power_rate(), base + buildings.generator_power_rate * 2.0, 0.001)
	_darken([first], 1.0)
	assert_eq(buildings.generator_count(), 1, "a dark one makes nothing")
	_run(1.2)
	assert_eq(buildings.generator_count(), 3, "it woke up, and the blueprint got built")
	buildings.ruin(first)
	assert_eq(buildings.generator_count(), 2)
	buildings.sell(second)
	assert_eq(buildings.generator_count(), 1)
	assert_eq(buildings.layout.count_of(BuildingCatalog.GENERATOR), 2, "the ruin still counts as owned")


func test_flow_is_shown_from_the_relay_to_what_it_feeds() -> void:
	var relay: int = _built(Vector2(20, 0), BuildingCatalog.TRANSMITTER)
	var rail: int = buildings.place(CORE_AT + Vector2(44, 0), BuildingCatalog.RAIL)
	_run(1.0)
	var line: Vector4 = Buildings._link_key(buildings.layout.position_of(relay), buildings.layout.position_of(rail))
	assert_gt(buildings._flow.get(line, 0.0), 0.0, "the building work is drawn from its relay")
	var trunk: Vector4 = Buildings._link_key(CORE_AT, buildings.layout.position_of(relay))
	assert_eq(buildings._flow.get(trunk, 0.0), 0.0, "nothing is drawn back to the core")
	var busiest: Array = buildings.network_stats()["busiest"]
	assert_false(busiest.is_empty())


func test_placing_costs_rubble_and_selling_refunds_it() -> void:
	var rubble: int = state.amount_of(ResourceCatalog.RUBBLE)
	var slot: int = buildings.buy(CORE_AT + Vector2(12, 0), BuildingCatalog.RAIL)
	assert_ne(slot, BuildingLayout.NO_BUILDING)
	assert_eq(state.amount_of(ResourceCatalog.RUBBLE), rubble - BuildingCatalog.RUBBLE_COSTS[BuildingCatalog.RAIL])
	assert_eq(buildings.sell(slot), BuildingCatalog.RUBBLE_COSTS[BuildingCatalog.RAIL])


func test_placing_is_refused_without_the_rubble() -> void:
	state.spend(state.amount_of(ResourceCatalog.RUBBLE) - 5)
	assert_eq(buildings.buy(CORE_AT + Vector2(12, 0), BuildingCatalog.GUN), BuildingLayout.NO_BUILDING)
	assert_eq(buildings.layout.slots().size(), 0)
	assert_eq(state.amount_of(ResourceCatalog.RUBBLE), 5)


func test_each_generator_costs_more_and_design_softens_the_rise() -> void:
	var base: int = BuildingCatalog.RUBBLE_COSTS[BuildingCatalog.GENERATOR]
	assert_eq(buildings.placement_cost(BuildingCatalog.GENERATOR), base)
	buildings.place(CORE_AT + Vector2(12, 0), BuildingCatalog.GENERATOR)
	buildings.place(CORE_AT + Vector2(-12, 0), BuildingCatalog.GENERATOR)
	assert_eq(buildings.placement_cost(BuildingCatalog.GENERATOR), roundi(base * 1.1 * 1.1), "+10% per generator owned")
	assert_eq(buildings.placement_cost(BuildingCatalog.GENERATOR, 1), roundi(base * pow(1.1, 3)), "pricing one more ahead")
	assert_eq(buildings.placement_cost(BuildingCatalog.GUN, 5), BuildingCatalog.RUBBLE_COSTS[BuildingCatalog.GUN],
		"other buildings have flat prices")
	buildings.apply_upgrade(UpgradeCatalog.GENERATOR_DESIGN, 2)
	assert_eq(buildings.placement_cost(BuildingCatalog.GENERATOR), roundi(base * 1.05 * 1.05), "+5% after two levels")


func test_overdrive_doubles_output_and_build_rates_and_costs_rubble() -> void:
	var normal: float = buildings.power_rate()
	var core_build: float = buildings.build_rate_of(Network.CORE)
	var refill: float = buildings.turret_refill_rate()
	assert_eq(buildings.rubble_cost_per_power(), 0, "build power is free without overdrive")
	buildings.toggle_overdrive()
	assert_almost_eq(buildings.power_rate(), normal * 2.0, 0.001)
	assert_almost_eq(buildings.build_rate_of(Network.CORE), core_build * 2.0, 0.001)
	assert_almost_eq(buildings.turret_refill_rate(), refill * 2.0, 0.001)
	assert_eq(buildings.rubble_cost_per_power(), 1)
	state.spend(50, ResourceCatalog.POWER)
	var rubble: int = state.amount_of(ResourceCatalog.RUBBLE)
	_run(2.0) # 2 s at twice the core's rate, 1 rubble per point.
	assert_almost_eq(state.amount_of(ResourceCatalog.RUBBLE), rubble - roundi(normal * 4.0), 1)


# Step 3 of the power grid (2026-12-23): the packet tracks' slots got the grid's jobs.
func test_grid_upgrades_raise_their_own_rates() -> void:
	var relay: int = _built(Vector2(20, 0), BuildingCatalog.TRANSMITTER)
	var core_build: float = buildings.build_rate_of(Network.CORE)
	var relay_build: float = buildings.build_rate_of(relay)
	var refill: float = buildings.turret_refill_rate()
	var power: float = buildings.power_rate()
	buildings.apply_upgrade(UpgradeCatalog.TRANSMITTER_BUILD_RATE, 2)
	assert_almost_eq(buildings.build_rate_of(relay), relay_build * 1.3, 0.001, "+15% a level")
	assert_almost_eq(buildings.build_rate_of(Network.CORE), core_build, 0.001, "not the core")
	buildings.apply_upgrade(UpgradeCatalog.CORE_BUILD_RATE, 2)
	assert_almost_eq(buildings.build_rate_of(Network.CORE), core_build * 1.3, 0.001)
	assert_almost_eq(buildings.power_rate(), power, 0.001, "building faster makes no more power")
	buildings.apply_upgrade(UpgradeCatalog.REFILL_RATE, 2)
	assert_almost_eq(buildings.turret_refill_rate(), refill * 1.3, 0.001)
	buildings.apply_upgrade(UpgradeCatalog.CORE_OUTPUT, 2)
	assert_gt(buildings.power_rate(), power, "Core output raises the core's power")
	assert_almost_eq(buildings.build_rate_of(Network.CORE), core_build * 1.3, 0.001, "but not its build rate")


func test_buying_past_the_building_limit_charges_nothing() -> void:
	buildings.layout.max_slots = 1
	state.add(ResourceCatalog.RUBBLE, 1000)
	assert_ne(buildings.buy(CORE_AT + Vector2(20, 0), BuildingCatalog.GUN), BuildingLayout.NO_BUILDING)
	var rubble: int = state.amount_of(ResourceCatalog.RUBBLE)
	assert_eq(buildings.buy(CORE_AT + Vector2(30, 0), BuildingCatalog.GUN), BuildingLayout.NO_BUILDING)
	assert_eq(state.amount_of(ResourceCatalog.RUBBLE), rubble, "no rubble taken for a refused building")
