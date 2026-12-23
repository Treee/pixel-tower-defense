# test_chip_scenarios

`test/scenarios/test_chip_scenarios.gd` · extends [ScenarioTest](ScenarioTest.md)

Misses chip rock (build order step 4; DESIGN.md "Erosion kept slow"): a gun bullet that misses and stops at stone wears that pixel, marked or not, so a fight against a rock face slowly breaks it. Guns that hit at once (bullets off) leave unmarked rock alone.

## Constants

- `BLOCK_AT: Vector2 = Vector2(32.0, 0.0)`: An unmarked block of stone east of the core, guns between it and the core, and the enemies coming out of the block's face so the guns fire toward the stone. Several guns: when one bullet kills a swarm the others aimed at it fly on, as in a real fight.
- `ROCK_HP_STONE: float = 4.0`: A stone pixel's hit points (ROCK_HP_STONE in common.glslinc).

Also: `BLOCK_HALF: int = 4`, `GUNS_AT: Array[Vector2]`, `SPAWN_AT: Vector2 = Vector2(25.0, 0.0)`

## Methods

- `test_missed_bullets_chip_unmarked_stone() -> void`
- `test_instant_hits_leave_unmarked_stone() -> void`
- `test_strays_chip_far_rock_less() -> void`: Momentum (user, 2026-12-21): past its gun's reach a bullet slows and weakens, so strays chip rock far behind the fight much less than rock right behind it. The far block's face is about 50 px from the guns, deep in the fade; the near one about 15 px, at full power.

## Private methods

`_paint_block`, `_count`, `_rock_damage_in_a_fight`

## Uses

[BuildingCatalog](BuildingCatalog.md), [BuildingLayout](BuildingLayout.md), [EnemyCatalog](EnemyCatalog.md), [PixelMaterial](PixelMaterial.md), [ScenarioTest](ScenarioTest.md)
