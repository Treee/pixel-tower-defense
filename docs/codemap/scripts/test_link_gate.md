# test_link_gate

`test/unit/test_link_gate.gd` · extends `GutTest`

LinkGate: each link lets at most `capacity` packets per second in, per direction.

## Properties

- `gate: LinkGate`

## Constants

`A: Vector2 = Vector2(0, 0)`, `B: Vector2 = Vector2(10, 0)`, `C: Vector2 = Vector2(0, 10)`

## Methods

- `before_each() -> void`
- `test_a_free_link_lets_one_in_then_is_busy() -> void`
- `test_load_reads_idle_busy_and_fades() -> void`
- `test_directions_and_links_are_separate() -> void`
- `test_throughput_matches_capacity() -> void`
- `test_slow_frames_keep_full_throughput() -> void`
- `test_an_idle_link_lets_no_burst_in() -> void`
- `test_a_node_scale_widens_every_link_touching_it() -> void`
- `test_zero_capacity_is_unlimited() -> void`
- `test_forget_idle_keeps_busy_links() -> void`

## Uses

[LinkGate](LinkGate.md)
