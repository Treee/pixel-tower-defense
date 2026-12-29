# test_grove_scenarios

`test/scenarios/test_grove_scenarios.gd` · extends [ScenarioTest](ScenarioTest.md)

Forest groves in a fight (issue #4): enemies find their way between the trunks without snagging, and a Drill's beam bores the trunks it crosses on its way to an enemy.

## Constants

- `GROVE_NEAR: int = 28`: A grove as dense as the Forest's thickest stands (world_generate.glsl tree_at), from the arena's top to its bottom so nothing walks round it, this far east of the core (px).
- `CORE_HP: int = 100000`: Enough that the crowd reaching the core doesn't end the run.

Also: `GROVE_FAR: int = 72`, `TREE_CELL: int = 6`, `TREE_CHANCE: float = 0.8`, `SPAWN_AT: Vector2 = Vector2(84.0, 0.0)`, `CROWD: int = 30`

## Methods

- `test_small_agents_dont_snag_on_trunks() -> void`
- `test_big_agents_dont_snag_on_trunks() -> void`
- `test_the_horde_doesnt_snag_on_trunks() -> void`
- `test_a_drill_bores_trunks_to_reach_an_enemy() -> void`: Trunks don't stop sight, so the Drill aims at an enemy behind them; its beam bores through.

## Private methods

`_plant_grove`, `_count`, `_end_game`, `_walkers`, `_all_home_in`, `_crosses_like_open_ground`

## Uses

[BuildingCatalog](BuildingCatalog.md), [BuildingLayout](BuildingLayout.md), [ElementCatalog](ElementCatalog.md), [EnemyCatalog](EnemyCatalog.md), [EnemyVariant](EnemyVariant.md), [PixelMaterial](PixelMaterial.md), [ScenarioTest](ScenarioTest.md)
