# test_pause_menu_scenarios

`test/scenarios/test_pause_menu_scenarios.gd` · extends [ScenarioTest](ScenarioTest.md)

Esc through the whole game: it cancels what is active first, then opens the pause menu, which holds the game still and gives back the time setting from before.

## Methods

- `test_escape_opens_the_menu_and_gives_the_speed_back() -> void`
- `test_a_paused_game_stays_paused_after_the_menu() -> void`
- `test_escape_cancels_the_tool_and_closes_windows_before_the_menu() -> void`
- `test_settings_from_the_menu_go_back_to_it() -> void`
- `test_escape_on_the_restart_question_goes_back_to_the_menu() -> void`
- `test_game_keys_do_nothing_under_the_menu() -> void`

## Private methods

`_start`, `_escape`, `_press`

## Uses

[BuildController](BuildController.md), [ScenarioTest](ScenarioTest.md)
