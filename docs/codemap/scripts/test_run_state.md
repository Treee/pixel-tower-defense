# test_run_state

`test/unit/test_run_state.gd` · extends `GutTest`

RunState's wallet: one amount per ResourceCatalog resource.

## Properties

- `state: RunState`

## Methods

- `before_each() -> void`
- `test_reset_starts_with_rubble_and_no_ore() -> void`
- `test_add_and_spend_touch_only_their_resource() -> void`
- `test_spend_refuses_when_short() -> void`
- `test_changes_are_announced() -> void`
- `test_income_past_the_cap_is_lost() -> void`
- `test_a_run_starts_with_a_full_power_pool() -> void`

## Uses

[ResourceCatalog](ResourceCatalog.md), [RunState](RunState.md)
