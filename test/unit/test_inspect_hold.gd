extends GutTest
## Right click: held it shows the cursor tooltip, let go quickly it cancels.

const TOOLTIP: PackedScene = preload("res://game/ui/hud/cursor_tooltip.tscn")
const HOLD_SECONDS: float = BuildController.INSPECT_HOLD_MSEC / 1000.0 + 0.1


func _right(pressed: bool) -> InputEventMouseButton:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT
	event.pressed = pressed
	return event


func _tooltip() -> CursorTooltip:
	var tooltip: CursorTooltip = TOOLTIP.instantiate()
	add_child_autofree(tooltip)
	tooltip.show_world({"title": "Stone", "status": "", "severity": BuildingInfo.Severity.OK,
		"lines": PackedStringArray()}, null)
	return tooltip


func _controller(tool: int) -> BuildController:
	var controller: BuildController = BuildController.new()
	add_child_autofree(controller)
	controller.set_process(false) # No buildings or run here; only the input is tested.
	controller.select_tool(tool)
	return controller


func test_tooltip_is_hidden_without_the_button() -> void:
	var tooltip: CursorTooltip = _tooltip()
	await wait_seconds(HOLD_SECONDS)
	assert_false(tooltip.visible)


func test_tooltip_shows_on_a_hold_and_hides_on_release() -> void:
	var tooltip: CursorTooltip = _tooltip()
	tooltip._input(_right(true))
	await wait_seconds(HOLD_SECONDS)
	assert_true(tooltip.visible, "held")
	tooltip._input(_right(false))
	assert_false(tooltip.visible, "let go")


func test_tooltip_hides_when_the_window_loses_focus() -> void:
	var tooltip: CursorTooltip = _tooltip()
	tooltip._input(_right(true))
	await wait_seconds(HOLD_SECONDS)
	tooltip.notification(NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	await wait_process_frames(2)
	assert_false(tooltip.visible)


func test_a_click_drops_the_tool_on_release() -> void:
	for tool: int in [BuildController.TOOL_WALL, BuildController.TOOL_MARK]:
		var controller: BuildController = _controller(tool)
		controller._unhandled_input(_right(true))
		assert_eq(controller.tool, tool, "still held")
		controller._unhandled_input(_right(false))
		assert_eq(controller.tool, BuildController.TOOL_NONE)


func test_a_hold_keeps_the_tool() -> void:
	for tool: int in [BuildController.TOOL_WALL, BuildController.TOOL_MARK]:
		var controller: BuildController = _controller(tool)
		controller._unhandled_input(_right(true))
		await wait_seconds(HOLD_SECONDS)
		controller._unhandled_input(_right(false))
		assert_eq(controller.tool, tool)


func test_a_release_without_a_press_on_the_world_does_nothing() -> void:
	var controller: BuildController = _controller(BuildController.TOOL_WALL)
	controller._unhandled_input(_right(false))
	assert_eq(controller.tool, BuildController.TOOL_WALL)


func test_escape_drops_the_tool_at_once() -> void:
	var controller: BuildController = _controller(BuildController.TOOL_WALL)
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = KEY_ESCAPE
	event.pressed = true
	controller._unhandled_input(event)
	assert_eq(controller.tool, BuildController.TOOL_NONE)
