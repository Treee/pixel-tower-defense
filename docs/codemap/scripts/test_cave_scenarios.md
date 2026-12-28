# test_cave_scenarios

`test/scenarios/test_cave_scenarios.gd` · extends [ScenarioTest](ScenarioTest.md)

The cave world's rock rules in play (DESIGN.md "Enemies and rock in the closed world"): flyers find their way through the tunnels, bosses crush walls but not rock, and a burrow whose pocket is barely dug open pours out its wave there and nowhere else.

## Constants

- `FIRST_NEST: int = 0`: The first nest takes the pocket just past the shell.

Also: `RING_RADIUS: float = 34.0`, `BOSS_SPOT: Vector2 = Vector2(0, -60)`

## Methods

- `test_flyers_follow_the_tunnels_to_the_core() -> void`
- `test_rock_stops_a_boss_that_walls_do_not() -> void`
- `test_a_barely_open_pocket_pours_its_wave_out_there() -> void`

## Private methods

`_tough_core`, `_dig`, `_ring`, `_count_of`, `_agents_in_rock`, `_boss_against`

## Uses

[CaveLayout](CaveLayout.md), [ElementCatalog](ElementCatalog.md), [EnemyCatalog](EnemyCatalog.md), [EnemyVariant](EnemyVariant.md), [PixelMaterial](PixelMaterial.md), [ScenarioTest](ScenarioTest.md)
