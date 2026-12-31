extends ScenarioTest
## Esc through the whole game: it cancels what is active first, then opens the pause menu, which
## holds the game still and gives back the time setting from before.


func test_escape_opens_the_menu_and_gives_the_speed_back() -> void:
	await _start()
	main.set_time(false, 2.0)
	await _escape()
	assert_true(main.hud.pause_menu.visible)
	assert_eq(Engine.time_scale, 0.0, "the game stands still")
	assert_true(world.frozen)
	await _escape()
	assert_false(main.hud.pause_menu.visible)
	assert_eq(Engine.time_scale, 2.0, "back at the speed from before")
	assert_false(world.frozen)


func test_a_paused_game_stays_paused_after_the_menu() -> void:
	await _start()
	main.set_time(true)
	await _escape()
	await _escape()
	assert_false(main.hud.pause_menu.visible)
	assert_eq(Engine.time_scale, 0.0)


func test_escape_cancels_the_tool_and_closes_windows_before_the_menu() -> void:
	await _start()
	main.hud.toggle_statistics()
	main.build_controller.select_tool(BuildController.TOOL_WALL)
	await _escape()
	assert_false(main.hud.statistics_window.visible, "the window first")
	assert_eq(main.build_controller.tool, BuildController.TOOL_WALL)
	await _escape()
	assert_eq(main.build_controller.tool, BuildController.TOOL_NONE, "then the tool")
	assert_false(main.hud.pause_menu.visible)
	await _escape()
	assert_true(main.hud.pause_menu.visible, "then the menu")


func test_settings_from_the_menu_go_back_to_it() -> void:
	await _start()
	await _escape()
	main.hud.pause_menu.settings_button.pressed.emit()
	assert_true(main.hud.settings_window.visible)
	assert_false(main.hud.pause_menu.center.visible, "one panel at a time")
	await _escape()
	assert_false(main.hud.settings_window.visible)
	assert_true(main.hud.pause_menu.center.is_visible_in_tree())
	assert_eq(Engine.time_scale, 0.0, "still paused")


func test_escape_on_the_restart_question_goes_back_to_the_menu() -> void:
	await _start()
	await _escape()
	main.hud.pause_menu.restart_button.pressed.emit()
	assert_true(main.hud.pause_menu.restart_dialog.visible)
	await _escape()
	assert_false(main.hud.pause_menu.restart_dialog.visible, "the question goes")
	assert_true(main.hud.pause_menu.visible, "the menu stays")


func test_game_keys_do_nothing_under_the_menu() -> void:
	await _start()
	await _escape()
	await _press(KEY_T)
	await _press(KEY_C)
	assert_false(main.hud.tech_window.visible)
	assert_false(main.hud.build_catalog.visible)
	assert_true(main.hud.pause_menu.visible)


# The scenario game with its HUD and build tools on: these tests are about their input.
func _start() -> void:
	await start_game()
	main.hud.visible = true
	main.build_controller.process_mode = Node.PROCESS_MODE_INHERIT


func _escape() -> void:
	await _press(KEY_ESCAPE)


func _press(key: Key) -> void:
	for pressed: bool in [true, false] as Array[bool]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = pressed
		get_viewport().push_input(event)
	await get_tree().process_frame
