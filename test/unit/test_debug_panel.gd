extends GutTest
## The debug panel's text helpers and the core heal cheat.


func test_time_reads_as_a_clock() -> void:
	assert_eq(DebugPanel.time_text(0.0), "00:00")
	assert_eq(DebugPanel.time_text(0.25), "06:00")
	assert_eq(DebugPanel.time_text(0.5), "12:00")
	assert_eq(DebugPanel.time_text(0.999), "23:59")


func test_unknown_actions_read_as_a_question_mark() -> void:
	assert_eq(DebugPanel.key_text(&"no_such_action"), "?")


func test_heal_core_restores_full_hp_but_not_a_dead_core() -> void:
	var state: RunState = RunState.new()
	add_child_autofree(state)
	state.reset()
	state.damage_core(30)
	state.heal_core()
	assert_eq(state.core_hp, state.core_max_hp)
	state.damage_core(state.core_max_hp)
	state.heal_core()
	assert_eq(state.core_hp, 0, "a destroyed core stays destroyed")
