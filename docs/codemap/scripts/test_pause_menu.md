# test_pause_menu

`test/unit/test_pause_menu.gd` · extends `GutTest`

The pause menu on its own: what it announces, and that ending a run asks first.

## Constants

`PAUSE_MENU: PackedScene = preload("res://game/ui/pause_menu.tscn")`

## Methods

- `before_each() -> void`
- `test_it_starts_closed() -> void`
- `test_opening_and_resuming_are_announced_once_each() -> void`
- `test_restart_and_quit_ask_first() -> void`

## Uses

[PauseMenu](PauseMenu.md)
