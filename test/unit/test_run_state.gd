extends GutTest
## RunState's wallet: one amount per ResourceCatalog resource.

var state: RunState


func before_each() -> void:
	state = autofree(RunState.new())
	state.start_rubble = 50
	state.reset()


func test_reset_starts_with_rubble_and_no_ore() -> void:
	assert_eq(state.amount_of(ResourceCatalog.RUBBLE), 50)
	assert_eq(state.amount_of(ResourceCatalog.ORE), 0)


func test_add_and_spend_touch_only_their_resource() -> void:
	state.add(ResourceCatalog.ORE, 7)
	assert_true(state.spend(5, ResourceCatalog.ORE))
	assert_eq(state.amount_of(ResourceCatalog.ORE), 2)
	assert_eq(state.amount_of(ResourceCatalog.RUBBLE), 50)


func test_spend_refuses_when_short() -> void:
	assert_false(state.spend(3, ResourceCatalog.ORE))
	assert_eq(state.amount_of(ResourceCatalog.ORE), 0)


func test_changes_are_announced() -> void:
	watch_signals(state)
	state.add(ResourceCatalog.ORE, 4)
	assert_signal_emitted_with_parameters(state, "resource_changed", [ResourceCatalog.ORE, 4])


func test_income_past_the_cap_is_lost() -> void:
	var state: RunState = autofree(RunState.new())
	state.reset()
	var cap: int = state.capacity_of(ResourceCatalog.ORE)
	watch_signals(state)
	assert_eq(state.add(ResourceCatalog.ORE, cap + 5, "Transmitters"), cap)
	assert_eq(state.amount_of(ResourceCatalog.ORE), cap)
	assert_signal_emitted_with_parameters(state, "resource_flowed", [ResourceCatalog.ORE, RunState.LOST, -5])


func test_a_run_starts_with_a_full_power_pool() -> void:
	var state: RunState = autofree(RunState.new())
	state.reset()
	assert_eq(state.amount_of(ResourceCatalog.POWER), state.capacity_of(ResourceCatalog.POWER))
	assert_true(state.spend(10, ResourceCatalog.POWER, "Construction"))
	assert_eq(state.room_for(ResourceCatalog.POWER), 10)


func test_core_repair_is_bought_with_essence() -> void:
	assert_eq(UpgradeCatalog.currency(UpgradeCatalog.CORE_REPAIR), ResourceCatalog.ESSENCE)
	assert_false(state.can_buy_upgrade(UpgradeCatalog.CORE_REPAIR), "no essence yet")
	state.add(ResourceCatalog.ESSENCE, 100)
	assert_true(state.buy_upgrade(UpgradeCatalog.CORE_REPAIR))
	assert_lt(state.amount_of(ResourceCatalog.ESSENCE), 100)


func test_core_does_not_repair_without_the_upgrade() -> void:
	state.damage_core(30)
	state.repair_core(600.0)
	assert_eq(state.core_hp, state.core_max_hp - 30)


func test_core_repairs_slowly_with_the_upgrade() -> void:
	state.add(ResourceCatalog.ESSENCE, 100)
	state.buy_upgrade(UpgradeCatalog.CORE_REPAIR)
	state.damage_core(30)
	for i: int in 61 * 60: # A minute (and a second, for float rounding) at 60 ticks a second.
		state.repair_core(1.0 / 60.0)
	var per_minute: float = UpgradeCatalog.core_repair_per_minute(1)
	assert_eq(state.core_hp, state.core_max_hp - 30 + floori(per_minute + 0.001))
	assert_lt(per_minute, 5.0, "repair stays slow")


func test_core_repair_stops_at_full_and_never_revives() -> void:
	state.add(ResourceCatalog.ESSENCE, 100)
	state.buy_upgrade(UpgradeCatalog.CORE_REPAIR)
	state.damage_core(1)
	state.repair_core(3600.0)
	assert_eq(state.core_hp, state.core_max_hp)
	state.damage_core(state.core_max_hp)
	state.repair_core(3600.0)
	assert_eq(state.core_hp, 0)
