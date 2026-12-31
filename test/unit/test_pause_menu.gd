extends GutTest
## The pause menu on its own: what it announces, and that ending a run asks first.

const PAUSE_MENU: PackedScene = preload("res://game/ui/pause_menu.tscn")

var _menu: PauseMenu


func before_each() -> void:
	_menu = PAUSE_MENU.instantiate()
	add_child_autofree(_menu)
	watch_signals(_menu)


func test_it_starts_closed() -> void:
	assert_false(_menu.visible)


func test_opening_and_resuming_are_announced_once_each() -> void:
	_menu.open()
	_menu.open()
	assert_true(_menu.visible)
	assert_signal_emit_count(_menu, "toggled", 1)
	_menu.resume_button.pressed.emit()
	assert_false(_menu.visible)
	assert_signal_emit_count(_menu, "toggled", 2)
	assert_signal_emitted_with_parameters(_menu, "toggled", [false])


func test_restart_and_quit_ask_first() -> void:
	_menu.open()
	_menu.restart_button.pressed.emit()
	assert_true(_menu.restart_dialog.visible)
	assert_signal_not_emitted(_menu, "restart_confirmed")
	_menu.restart_dialog.confirmed.emit()
	assert_signal_emitted(_menu, "restart_confirmed")
	_menu.restart_dialog.hide()
	_menu.quit_button.pressed.emit()
	assert_true(_menu.quit_dialog.visible)
	assert_signal_not_emitted(_menu, "quit_confirmed")
	_menu.quit_dialog.confirmed.emit()
	assert_signal_emitted(_menu, "quit_confirmed")
