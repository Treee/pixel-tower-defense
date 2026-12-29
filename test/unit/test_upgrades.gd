extends GutTest
## Upgrade tracks: costs and effects from UpgradeCatalog, levels bought in RunState (economy
## with rubble, combat and unlocks with ore).

var state: RunState


func before_each() -> void:
	state = autofree(RunState.new())
	state.reset()


func test_cost_grows_per_level() -> void:
	var track: int = UpgradeCatalog.TRANSMITTER_BUILD_RATE
	assert_eq(UpgradeCatalog.cost(track, 0), UpgradeCatalog.BASE_COSTS[track])
	assert_gt(UpgradeCatalog.cost(track, 1), UpgradeCatalog.cost(track, 0))
	assert_eq(UpgradeCatalog.cost(track, 2), roundi(UpgradeCatalog.BASE_COSTS[track] * 1.6 * 1.6))


func test_scale_adds_a_step_per_level() -> void:
	assert_eq(UpgradeCatalog.scale(UpgradeCatalog.REFILL_RATE, 0), 1.0)
	assert_almost_eq(UpgradeCatalog.scale(UpgradeCatalog.REFILL_RATE, 3), 1.45, 0.0001)


func test_a_run_starts_at_level_zero() -> void:
	for track: int in UpgradeCatalog.count():
		assert_eq(state.upgrade_level(track), 0)


func test_buying_spends_ore_and_raises_the_level() -> void:
	var track: int = UpgradeCatalog.combat_track(BuildingCatalog.GUN, UpgradeCatalog.Stat.DAMAGE)
	var cost: int = state.upgrade_cost(track)
	state.add(ResourceCatalog.ORE, cost + 3)
	watch_signals(state)
	assert_true(state.buy_upgrade(track))
	assert_eq(state.upgrade_level(track), 1)
	assert_eq(state.amount_of(ResourceCatalog.ORE), 3)
	assert_signal_emitted_with_parameters(state, "upgrade_changed", [track, 1])
	assert_gt(state.upgrade_cost(track), cost, "the next level costs more")


func test_buying_refuses_without_enough_ore() -> void:
	var track: int = UpgradeCatalog.combat_track(BuildingCatalog.GUN, UpgradeCatalog.Stat.FIRE_RATE)
	state.add(ResourceCatalog.ORE, state.upgrade_cost(track) - 1)
	assert_false(state.buy_upgrade(track))
	assert_eq(state.upgrade_level(track), 0)


func test_buying_stops_at_the_max_level() -> void:
	var track: int = UpgradeCatalog.combat_track(BuildingCatalog.GUN, UpgradeCatalog.Stat.RANGE) # 5 levels, all under the ore cap.
	for i: int in UpgradeCatalog.MAX_LEVELS[track]:
		state.add(ResourceCatalog.ORE, state.upgrade_cost(track)) # Ore is capped: add per level.
		assert_true(state.buy_upgrade(track))
	state.add(ResourceCatalog.ORE, 100)
	var ore_left: int = state.amount_of(ResourceCatalog.ORE)
	assert_false(state.buy_upgrade(track), "maxed tracks can't be bought")
	assert_eq(state.amount_of(ResourceCatalog.ORE), ore_left)


func test_reset_clears_levels() -> void:
	assert_true(state.buy_upgrade(UpgradeCatalog.TRANSMITTER_BUILD_RATE))
	state.reset()
	assert_eq(state.upgrade_level(UpgradeCatalog.TRANSMITTER_BUILD_RATE), 0)


func test_combat_and_unlock_tracks_map_to_turret_kinds() -> void:
	var rail_range: int = UpgradeCatalog.combat_track(BuildingCatalog.RAIL, UpgradeCatalog.Stat.RANGE)
	assert_eq(UpgradeCatalog.NAMES[rail_range], "Drill range")
	assert_eq(UpgradeCatalog.kind_of(rail_range), BuildingCatalog.RAIL)
	assert_eq(UpgradeCatalog.NAMES[UpgradeCatalog.unlock_track(BuildingCatalog.PULSE)], "Unlock emitter")
	assert_eq(UpgradeCatalog.unlock_track(BuildingCatalog.GUN), -1, "the gun needs no unlock")
	assert_eq(UpgradeCatalog.unlock_track(BuildingCatalog.TRANSMITTER), -1)
	assert_eq(UpgradeCatalog.kind_of(UpgradeCatalog.unlock_track(BuildingCatalog.MORTAR)), BuildingCatalog.MORTAR)


func test_a_run_starts_with_only_the_gun_unlocked() -> void:
	assert_true(state.is_unlocked(BuildingCatalog.GUN))
	assert_true(state.is_unlocked(BuildingCatalog.TRANSMITTER))
	assert_false(state.is_unlocked(BuildingCatalog.RAIL))
	assert_false(state.is_unlocked(BuildingCatalog.MORTAR))
	assert_false(state.is_unlocked(BuildingCatalog.PULSE))


func test_locked_turret_tracks_wait_for_the_unlock() -> void:
	state.add(ResourceCatalog.ORE, 1000)
	var damage: int = UpgradeCatalog.combat_track(BuildingCatalog.MORTAR, UpgradeCatalog.Stat.DAMAGE)
	assert_false(state.buy_upgrade(damage), "mortar upgrades need the mortar first")
	assert_true(state.buy_upgrade(UpgradeCatalog.unlock_track(BuildingCatalog.MORTAR)))
	assert_true(state.is_unlocked(BuildingCatalog.MORTAR))
	assert_false(state.buy_upgrade(UpgradeCatalog.unlock_track(BuildingCatalog.MORTAR)), "an unlock is bought once")
	assert_true(state.buy_upgrade(damage))
	assert_true(state.buy_upgrade(UpgradeCatalog.combat_track(BuildingCatalog.GUN, UpgradeCatalog.Stat.FIRE_RATE)),
		"gun tracks are open from the start")


func test_economy_costs_rubble_and_combat_costs_ore() -> void:
	assert_eq(UpgradeCatalog.currency(UpgradeCatalog.TRANSMITTER_BUILD_RATE), ResourceCatalog.RUBBLE)
	assert_eq(UpgradeCatalog.currency(UpgradeCatalog.DEBRIS_EFFICIENCY), ResourceCatalog.RUBBLE)
	assert_eq(UpgradeCatalog.currency(UpgradeCatalog.combat_track(BuildingCatalog.GUN, UpgradeCatalog.Stat.DAMAGE)),
		ResourceCatalog.ORE)
	assert_eq(UpgradeCatalog.currency(UpgradeCatalog.unlock_track(BuildingCatalog.RAIL)), ResourceCatalog.ORE)
	var rubble: int = state.amount_of(ResourceCatalog.RUBBLE)
	assert_true(state.buy_upgrade(UpgradeCatalog.TRANSMITTER_BUILD_RATE))
	assert_eq(state.amount_of(ResourceCatalog.RUBBLE), rubble - UpgradeCatalog.BASE_COSTS[UpgradeCatalog.TRANSMITTER_BUILD_RATE])


func test_debris_efficiency_and_generator_rise_levels() -> void:
	assert_almost_eq(UpgradeCatalog.debris_efficiency(0), 0.5, 0.001, "half the rubble drops at the start")
	assert_almost_eq(UpgradeCatalog.debris_efficiency(UpgradeCatalog.MAX_LEVELS[UpgradeCatalog.DEBRIS_EFFICIENCY]), 1.0, 0.001,
		"all of it drops at the last level")
	assert_almost_eq(UpgradeCatalog.generator_rise(0), 0.10, 0.001)
	assert_almost_eq(UpgradeCatalog.generator_rise(UpgradeCatalog.MAX_LEVELS[UpgradeCatalog.GENERATOR_DESIGN]), 0.025, 0.001)


func test_storage_tracks_cost_rubble_and_raise_the_cap() -> void:
	var track: int = UpgradeCatalog.storage_track(ResourceCatalog.POWER)
	assert_eq(UpgradeCatalog.currency(track), ResourceCatalog.RUBBLE)
	var rubble: int = state.amount_of(ResourceCatalog.RUBBLE)
	var cap: int = state.capacity_of(ResourceCatalog.POWER)
	assert_true(state.buy_upgrade(track))
	assert_eq(state.amount_of(ResourceCatalog.RUBBLE), rubble - UpgradeCatalog.BASE_COSTS[track])
	assert_eq(state.capacity_of(ResourceCatalog.POWER), cap * 2, "each storage level doubles the cap")


func test_storage_outgrows_every_price() -> void:
	# Saving up must never hit a wall: with storage kept level with a track, the cap stays
	# above that track's next price.
	for track: int in UpgradeCatalog.count():
		var resource: int = UpgradeCatalog.currency(track)
		var storage: int = UpgradeCatalog.storage_track(resource)
		for level: int in UpgradeCatalog.MAX_LEVELS[track]:
			var cap: float = ResourceCatalog.BASE_CAPACITY[resource] * UpgradeCatalog.scale(storage, mini(level, UpgradeCatalog.MAX_LEVELS[storage]))
			assert_true(UpgradeCatalog.cost(track, level) <= cap,
				"%s level %d fits under %s storage level %d" % [UpgradeCatalog.NAMES[track], level + 1, ResourceCatalog.NAMES[resource], level])


func test_catalog_tables_match() -> void:
	for table: Array in [UpgradeCatalog.GROUPS, UpgradeCatalog.DESCRIPTIONS, UpgradeCatalog.BASE_COSTS,
			UpgradeCatalog.STEPS, UpgradeCatalog.MAX_LEVELS]:
		assert_eq(table.size(), UpgradeCatalog.count())


func test_a_level_above_the_cap_needs_storage_first() -> void:
	var track: int = UpgradeCatalog.combat_track(BuildingCatalog.GUN, UpgradeCatalog.Stat.DAMAGE)
	assert_false(state.needs_storage(track), "level 1 fits under the ore cap")
	while UpgradeCatalog.cost(track, state.upgrade_level(track)) <= state.capacity_of(ResourceCatalog.ORE):
		state.add(ResourceCatalog.ORE, state.upgrade_cost(track))
		assert_true(state.buy_upgrade(track))
	assert_true(state.needs_storage(track), "the next level costs more than the core holds")
	while state.needs_storage(track):
		assert_true(state.buy_upgrade(UpgradeCatalog.storage_track(ResourceCatalog.ORE)), "Ore storage costs rubble")
	state.add(ResourceCatalog.ORE, state.upgrade_cost(track))
	assert_false(state.needs_storage(track))
	assert_true(state.buy_upgrade(track), "with more storage the level can be bought")


func test_every_track_is_on_one_of_three_tabs() -> void:
	assert_eq(UpgradeCatalog.tab_of(UpgradeCatalog.CORE_BUILD_RATE), UpgradeCatalog.Tab.UTILITY, "the network")
	assert_eq(UpgradeCatalog.tab_of(UpgradeCatalog.PICKUP_SPEED), UpgradeCatalog.Tab.ECONOMY, "income")
	assert_eq(UpgradeCatalog.tab_of(UpgradeCatalog.RUBBLE_STORAGE), UpgradeCatalog.Tab.ECONOMY, "storage")
	assert_eq(UpgradeCatalog.tab_of(UpgradeCatalog.unlock_track(BuildingCatalog.FLAME)), UpgradeCatalog.Tab.COMBAT)
	assert_eq(UpgradeCatalog.tab_of(UpgradeCatalog.combat_track(BuildingCatalog.GUN, UpgradeCatalog.Stat.RANGE)),
		UpgradeCatalog.Tab.COMBAT)


func test_sight_tracks() -> void:
	assert_eq(UpgradeCatalog.currency(UpgradeCatalog.SIGHT_RANGE), ResourceCatalog.RUBBLE)
	assert_eq(UpgradeCatalog.tab_of(UpgradeCatalog.MAST_HEIGHT), UpgradeCatalog.Tab.UTILITY)
	assert_almost_eq(UpgradeCatalog.scale(UpgradeCatalog.SIGHT_RANGE, 2), 1.3, 0.001)
	assert_eq(UpgradeCatalog.effect_text(UpgradeCatalog.MAST_HEIGHT, 2), "+2 levels")
	assert_true(UpgradeCatalog.is_maxed(UpgradeCatalog.MAST_HEIGHT, 3))


# User, 2026-12-15: mortars ran dry after a shot or two.
func test_magazine_size_raises_every_turrets_magazine() -> void:
	var state: RunState = autofree(RunState.new())
	state.reset()
	var buildings: Buildings = autofree(Buildings.new())
	buildings.setup(state, Vector2(64, 64), 4.0)
	assert_eq(buildings.magazine_of(BuildingCatalog.MORTAR), 8.0, "the mortar starts with 8 (was 4)")
	buildings.apply_upgrade(UpgradeCatalog.MAGAZINE_SIZE, 2)
	assert_almost_eq(buildings.magazine_of(BuildingCatalog.MORTAR), 12.0, 0.01, "+25% a level")
	assert_almost_eq(buildings.magazine_of(BuildingCatalog.GUN), 60.0, 0.01)
	assert_eq(buildings.magazine_of(BuildingCatalog.TRANSMITTER), 0.0)
	assert_eq(UpgradeCatalog.currency(UpgradeCatalog.MAGAZINE_SIZE), ResourceCatalog.RUBBLE)


func test_flame_is_a_turret_with_its_own_tracks_and_unlock() -> void:
	assert_true(BuildingCatalog.is_turret(BuildingCatalog.FLAME))
	assert_false(BuildingCatalog.is_turret(BuildingCatalog.TRANSMITTER))
	for table: Array in [BuildingCatalog.COSTS, BuildingCatalog.RUBBLE_COSTS, BuildingCatalog.HP, BuildingCatalog.RANGES,
			BuildingCatalog.SIGHTS, BuildingCatalog.MAGAZINES, BuildingCatalog.AMMO_PER_PACKET, BuildingCatalog.WHITELISTS,
			BuildingCatalog.COLORS, BuildingCatalog.DESCRIPTIONS]:
		assert_eq(table.size(), BuildingCatalog.NAMES.size())
	assert_eq(BuildingCatalog.WHITELISTS[BuildingCatalog.FLAME] & 0x8, 0, "flames can't hit flyers")
	var unlock: int = UpgradeCatalog.unlock_track(BuildingCatalog.FLAME)
	assert_eq(UpgradeCatalog.NAMES[unlock], "Unlock sprayer")
	assert_eq(UpgradeCatalog.kind_of(UpgradeCatalog.combat_track(BuildingCatalog.FLAME, UpgradeCatalog.Stat.RANGE)), BuildingCatalog.FLAME)
	assert_eq(UpgradeCatalog.required_unlock(UpgradeCatalog.combat_track(BuildingCatalog.FLAME, UpgradeCatalog.Stat.DAMAGE)), unlock)
	assert_lte(BuildController.TOOL_ORDER.size(), QuickbarLayout.ROWS * QuickbarLayout.ROW_SIZE, "a quickbar slot for every tool")
	assert_eq(BuildController.key_of(BuildController.TOOL_ORDER.find(BuildingCatalog.FLAME)), 9)
