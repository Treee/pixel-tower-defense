extends GutTest
## Build power supply: the pool, ammo as build power, overdrive, and who gets the next packet
## (each relay's supply mode and connection order).

const CORE_AT: Vector2 = Vector2(64, 64)

var state: RunState
var buildings: Buildings


func before_each() -> void:
	state = autofree(RunState.new())
	state.reset()
	buildings = autofree(Buildings.new())
	buildings.setup(state, CORE_AT, 4.0)
	buildings.core_power_rate = 3.0  # The rates these tests were written for (default 10 since
	buildings.core_packet_rate = 4.0  # 2026-12-15); they test scheduling, not the defaults.


func _run(seconds: float) -> void:
	for i: int in roundi(seconds / 0.05):
		buildings._process(0.05)


# Build power sent so far to [param slot] (arrived plus on the way).
func _power_sent(slot: int) -> int:
	return buildings.layout.progress_of(slot) + buildings._power_in_flight.get(slot, 0)


# A transmitter at [param at], built at once.
func _built_transmitter(at: Vector2) -> int:
	var slot: int = buildings.place(at, BuildingCatalog.TRANSMITTER)
	buildings._deliver_power(slot, BuildingCatalog.COSTS[BuildingCatalog.TRANSMITTER])
	return slot


func test_first_come_is_the_default_and_finishes_the_oldest_first() -> void:
	assert_eq(buildings.scheduler.mode_of(Network.CORE), SupplyScheduler.Mode.FIRST_COME)
	var first: int = buildings.place(CORE_AT + Vector2(12, 0), BuildingCatalog.GUN)
	var second: int = buildings.place(CORE_AT + Vector2(-12, 0), BuildingCatalog.GUN)
	_run(1.0)
	assert_gt(_power_sent(first), 0)
	assert_eq(_power_sent(second), 0, "the newer blueprint waits until the first is paid")


func test_round_robin_serves_connections_in_turn() -> void:
	buildings.toggle_supply_mode(Network.CORE)
	var first: int = buildings.place(CORE_AT + Vector2(12, 0), BuildingCatalog.GUN)
	var second: int = buildings.place(CORE_AT + Vector2(-12, 0), BuildingCatalog.GUN)
	_run(1.0)
	assert_gt(_power_sent(second), 0, "the newer blueprint gets packets too")
	assert_almost_eq(_power_sent(first), _power_sent(second), 1, "one packet each, in turn")


func test_connection_order_decides_who_goes_first() -> void:
	buildings.toggle_supply_mode(Network.CORE)
	var first: int = buildings.place(CORE_AT + Vector2(12, 0), BuildingCatalog.GUN)
	var second: int = buildings.place(CORE_AT + Vector2(-12, 0), BuildingCatalog.GUN)
	buildings.move_connection(Network.CORE, second, -1)
	assert_eq(buildings.scheduler.connections(Network.CORE, buildings.network), [second, first])
	buildings._process(0.3) # Exactly one packet.
	assert_eq(_power_sent(second), 1)
	assert_eq(_power_sent(first), 0)


func test_each_relay_has_its_own_mode() -> void:
	# The core serves first come; the transmitter's three guns share in round robin.
	var relay: int = _built_transmitter(CORE_AT + Vector2(20, 0))
	buildings.toggle_supply_mode(relay)
	var guns: Array[int] = []
	for offset: Vector2 in [Vector2(36, 0), Vector2(30, 8), Vector2(30, -8)]:
		guns.append(buildings.place(CORE_AT + offset, BuildingCatalog.GUN))
	_run(1.5)
	for gun: int in guns:
		assert_gt(_power_sent(gun), 0, "every gun on the round robin branch got packets")
	buildings.toggle_supply_mode(relay)
	assert_eq(buildings.scheduler.mode_of(relay), SupplyScheduler.Mode.FIRST_COME)


func test_packets_draw_from_the_pool_and_production_refills_it() -> void:
	var full: int = state.capacity_of(ResourceCatalog.POWER)
	var rubble: int = state.amount_of(ResourceCatalog.RUBBLE)
	buildings.place(CORE_AT + Vector2(12, 0), BuildingCatalog.GUN)
	_run(10.0)
	assert_eq(state.amount_of(ResourceCatalog.POWER), full, "refilled after the gun and its ammo")
	assert_eq(state.amount_of(ResourceCatalog.RUBBLE), rubble, "build power is free: no rubble burned")


func test_a_full_pool_burns_no_rubble() -> void:
	var rubble: int = state.amount_of(ResourceCatalog.RUBBLE)
	_run(5.0)
	assert_eq(state.amount_of(ResourceCatalog.RUBBLE), rubble)


func test_build_power_becomes_shots_at_the_turret() -> void:
	var slot: int = buildings.place(CORE_AT + Vector2(12, 0), BuildingCatalog.GUN)
	_run(10.0)
	assert_almost_eq(buildings._ammo[slot], float(BuildingCatalog.MAGAZINES[BuildingCatalog.GUN]), 0.01)
	buildings._ammo[slot] = 0.0
	watch_signals(state)
	buildings._process(0.3) # One packet: 1 build power.
	assert_signal_emitted_with_parameters(state, "resource_flowed", [ResourceCatalog.POWER, "Ammo", -1])
	_run(1.0)
	assert_gte(buildings._ammo[slot], float(BuildingCatalog.AMMO_PER_PACKET[BuildingCatalog.GUN]),
		"one build power gives a gun its shots per build power")


func test_ammo_efficiency_gives_more_shots_per_build_power() -> void:
	var base: float = buildings.shots_per_power(BuildingCatalog.GUN)
	assert_almost_eq(base, 5.0, 0.001, "a gun gets 5 shots per build power at the start")
	buildings.apply_upgrade(UpgradeCatalog.AMMO_EFFICIENCY, 10)
	assert_almost_eq(buildings.shots_per_power(BuildingCatalog.GUN), base * 2.5, 0.001)
	assert_almost_eq(buildings.shots_per_power(BuildingCatalog.MORTAR), 0.5 * 2.5, 0.001)


func test_a_full_link_does_not_hold_up_other_branches() -> void:
	var first: int = buildings.place(CORE_AT + Vector2(12, 0), BuildingCatalog.GUN)
	var second: int = buildings.place(CORE_AT + Vector2(-12, 0), BuildingCatalog.GUN)
	buildings._gate.capacity = 0.5 # One packet per 2 s on each link.
	_run(0.6) # The core's rate allows 2 packets.
	assert_eq(_power_sent(first), 1, "the oldest gets one, then its link is full")
	assert_eq(_power_sent(second), 1, "the core serves the other link instead of waiting")


func test_link_capacity_upgrade_and_overdrive_widen_links() -> void:
	assert_almost_eq(buildings.link_rate(), 4.0, 0.001)
	buildings.apply_upgrade(UpgradeCatalog.LINK_CAPACITY, 2)
	assert_almost_eq(buildings.link_rate(), 6.0, 0.001, "+25% per level")
	buildings.toggle_overdrive()
	assert_almost_eq(buildings._gate.capacity, 12.0, 0.001, "overdrive doubles the upgraded rate")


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


func test_overdrive_doubles_output_and_costs_rubble() -> void:
	var normal: float = buildings.power_rate()
	var packets: float = buildings.packet_rate()
	assert_eq(buildings.rubble_cost_per_power(), 0, "build power is free without overdrive")
	buildings.toggle_overdrive()
	assert_almost_eq(buildings.power_rate(), normal * 2.0, 0.001)
	assert_almost_eq(buildings.packet_rate(), packets * 2.0, 0.001)
	assert_eq(buildings.rubble_cost_per_power(), 1)
	state.spend(50, ResourceCatalog.POWER)
	var rubble: int = state.amount_of(ResourceCatalog.RUBBLE)
	_run(2.0) # 12 build power at 1 rubble each.
	assert_eq(state.amount_of(ResourceCatalog.RUBBLE), rubble - 12)


func test_extractor_mode_cycles_gather_cut_marked_clear_all() -> void:
	var slot: int = buildings.place(CORE_AT + Vector2(10, 0), BuildingCatalog.EXTRACTOR)
	var seen: Array[Buildings.ExtractorMode] = [buildings.mode_of(slot)]
	for i: int in 3:
		buildings.toggle_mode(slot)
		seen.append(buildings.mode_of(slot))
	assert_eq(seen, [Buildings.ExtractorMode.GATHER, Buildings.ExtractorMode.EXTRACT,
		Buildings.ExtractorMode.CLEAR, Buildings.ExtractorMode.GATHER] as Array[Buildings.ExtractorMode])
	assert_false(Buildings.is_cutting(Buildings.ExtractorMode.GATHER))
	assert_true(Buildings.is_cutting(Buildings.ExtractorMode.CLEAR))


func test_packets_through_a_transmitter_level_it_and_widen_its_links() -> void:
	var relay: int = _built_transmitter(CORE_AT + Vector2(20, 0))
	var gun: int = buildings.place(CORE_AT + Vector2(38, 0), BuildingCatalog.GUN)
	_run(10.0)
	assert_true(buildings.network.relay_of(gun) == relay, "the gun hangs off the transmitter")
	assert_gt(buildings._xp.get(relay, 0.0), 0.0, "packets passing earn the transmitter XP")
	var core_at: Vector2 = CORE_AT
	var relay_at: Vector2 = buildings.layout.position_of(relay)
	assert_almost_eq(buildings._gate.capacity_of(core_at, relay_at), buildings.link_rate(), 0.001)
	buildings._xp[relay] = RelayLevels.xp_for(2) - 1.0
	buildings._gate.capacity = 0.0 # Unlimited, so the next packet surely enters.
	assert_true(buildings._enter(core_at, relay_at))
	assert_eq(buildings.level_of(relay), 2)
	buildings._gate.capacity = buildings.link_rate()
	assert_almost_eq(buildings._gate.capacity_of(core_at, relay_at), buildings.link_rate() * 1.4, 0.001,
		"level 2 widens its trunk by 40%")
	assert_eq(buildings.info(relay).level, 2)


func test_extractors_ship_full_loads_at_once_and_part_loads_after_a_wait() -> void:
	var slot: int = buildings.place(CORE_AT + Vector2(12, 0), BuildingCatalog.EXTRACTOR)
	buildings._deliver_power(slot, BuildingCatalog.COSTS[BuildingCatalog.EXTRACTOR])
	var full: float = BuildingCatalog.AMMO_PER_PACKET[BuildingCatalog.EXTRACTOR]
	buildings._store[slot] = Vector2(full - 2.0, 0.0)
	_run(buildings.extractor_ship_wait * 0.5)
	assert_eq(buildings._store[slot].x, full - 2.0, "a part load waits")
	_run(buildings.extractor_ship_wait)
	assert_eq(buildings._store[slot].x, 0.0, "after the wait it goes anyway")
	buildings._store[slot] = Vector2(full * 2.0 + 1.0, 0.0)
	_run(1.1) # Two packets at the base 2 packets/s.
	assert_eq(buildings._store[slot].x, 1.0, "full loads go as fast as packets allow, the rest waits")


# A packet of 1 build power for [param target], let onto its first link from the core.
func _packet_to(target: int) -> Buildings.Packet:
	assert_true(buildings._launch(Network.CORE, target, Buildings.Cargo.POWER, 1.0, ""))
	buildings._power_in_flight[target] = 1
	return buildings._packets[buildings._packets.size() - 1]


func test_a_packet_on_a_cut_link_is_lost_and_its_target_asks_again() -> void:
	var relay: int = _built_transmitter(CORE_AT + Vector2(20, 0))
	var gun: int = buildings.place(CORE_AT + Vector2(36, 0), BuildingCatalog.GUN)
	_packet_to(gun) # On the core -> transmitter link.
	buildings.sell(relay)
	assert_eq(buildings._packets.size(), 0, "it leaves the network")
	assert_eq(buildings._power_in_flight.get(gun, 0), 0, "no longer counted as on its way")


func test_a_packet_whose_way_ahead_is_cut_turns_at_its_relay() -> void:
	var first_at: Vector2 = CORE_AT + Vector2(20, 0)
	var first: int = _built_transmitter(first_at)
	var middle: int = _built_transmitter(CORE_AT + Vector2(40, 0))
	var branch: int = _built_transmitter(CORE_AT + Vector2(38, 10))
	var gun: int = buildings.place(CORE_AT + Vector2(56, 0), BuildingCatalog.GUN)
	var packet: Buildings.Packet = _packet_to(gun)
	assert_eq(packet.next, first, "the only way out of the core")
	packet.node = first # Waiting at the first transmitter.
	packet.from = first_at
	packet.entered = false
	buildings.sell(middle)
	assert_eq(buildings._packets.size(), 1, "it stays in the network")
	assert_eq(buildings._step(packet), Buildings.Step.MOVED)
	assert_eq(packet.next, branch, "round by the other relay")
	assert_eq(buildings._power_in_flight.get(gun, 0), 1)


# Transmitter mesh (user, 2026-12-16): two transmitters side by side both carry packets to what
# lies beyond them; a packet takes the free one when the other's link is full.
func test_parallel_transmitters_share_the_load() -> void:
	var upper: int = _built_transmitter(CORE_AT + Vector2(16, -8))
	var lower: int = _built_transmitter(CORE_AT + Vector2(16, 8))
	_built_transmitter(CORE_AT + Vector2(36, 0))
	var gun: int = buildings.place(CORE_AT + Vector2(52, 0), BuildingCatalog.GUN)
	var nexts: Array[int] = []
	for i: int in 2:
		nexts.append(_packet_to(gun).next)
	assert_eq(nexts, [upper, lower] as Array[int], "the second packet takes the other transmitter")
	assert_false(buildings._launch(Network.CORE, gun, Buildings.Cargo.POWER, 1.0, ""),
		"both links full: nothing more sets out this instant")


func test_a_packet_routes_round_a_lost_transmitter() -> void:
	var upper: int = _built_transmitter(CORE_AT + Vector2(16, -8))
	var lower: int = _built_transmitter(CORE_AT + Vector2(16, 8))
	_built_transmitter(CORE_AT + Vector2(36, 0))
	var gun: int = buildings.place(CORE_AT + Vector2(52, 0), BuildingCatalog.GUN)
	buildings.sell(upper)
	assert_true(buildings.network.is_linked(gun), "still connected through the other one")
	assert_eq(_packet_to(gun).next, lower)


# The three request queues (user, 2026-12-15): a turret built while a long build order is still
# queued gets ammo in turn with construction, not after it.
func test_ammo_does_not_wait_behind_a_long_build_order() -> void:
	var gun: int = buildings.place(CORE_AT + Vector2(12, 0), BuildingCatalog.GUN)
	buildings._deliver_power(gun, BuildingCatalog.COSTS[BuildingCatalog.GUN])
	assert_true(buildings.layout.is_built(gun))
	var blueprints: Array[int] = []
	for i: int in 6:
		blueprints.append(buildings.place(CORE_AT + Vector2(-12, -18 + i * 7), BuildingCatalog.RAIL))
	buildings._ammo[gun] = 0.0 # Empty magazine: it starts wanting ammo now, after the blueprints.
	buildings._update_ammo_requests()
	_run(1.0)
	var built: int = 0
	for slot: int in blueprints:
		built += _power_sent(slot)
	assert_gt(buildings._ammo_in_flight.get(gun, 0.0) + buildings._ammo.get(gun, 0.0), 0.0, "ammo went out within a second")
	assert_gt(built, 0, "construction kept going too")


func test_queues_take_turns() -> void:
	var gun: int = buildings.place(CORE_AT + Vector2(12, 0), BuildingCatalog.GUN)
	buildings._deliver_power(gun, BuildingCatalog.COSTS[BuildingCatalog.GUN])
	buildings._ammo[gun] = 0.0
	buildings._update_ammo_requests()
	var rail: int = buildings.place(CORE_AT + Vector2(-12, 0), BuildingCatalog.RAIL)
	buildings._process(0.5) # Two packets at the core's 4 a second.
	assert_eq(_power_sent(rail), 1, "one packet to construction")
	assert_gt(buildings._ammo_in_flight.get(gun, 0.0) + buildings._ammo.get(gun, 0.0), 0.0, "and one as ammo")


func test_transmitter_blueprints_are_built_before_older_ones() -> void:
	var rails: Array[int] = []
	for i: int in 3:
		rails.append(buildings.place(CORE_AT + Vector2(-12, -10 + i * 7), BuildingCatalog.RAIL))
	var relay: int = buildings.place(CORE_AT + Vector2(14, 0), BuildingCatalog.TRANSMITTER)
	# Two packets at the core's 4 a second, both to construction; frames of 0.05 s, as one
	# half-second frame lets only one packet onto the transmitter's link (the next goes elsewhere).
	_run(0.5)
	assert_eq(_power_sent(relay), 2, "the newest blueprint, a transmitter, got both packets")
	for slot: int in rails:
		assert_eq(_power_sent(slot), 0, "the older rail blueprints waited")


func test_relay_connections_update_after_the_network_changes() -> void:
	var scheduler: SupplyScheduler = SupplyScheduler.new()
	var layout: BuildingLayout = BuildingLayout.new(Vector2(64, 64), 0.0)
	var network: Network = Network.new(Vector2(64, 64), 24.0)
	var first: int = layout.add(Vector2(80, 64), BuildingCatalog.GUN, 0)
	network.rebuild(layout)
	assert_eq(scheduler.connections(Network.CORE, network), [first] as Array[int])
	var second: int = layout.add(Vector2(64, 80), BuildingCatalog.GUN, 0)
	network.rebuild(layout)
	assert_eq(scheduler.connections(Network.CORE, network), [first, second] as Array[int])
