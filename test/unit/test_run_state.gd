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
