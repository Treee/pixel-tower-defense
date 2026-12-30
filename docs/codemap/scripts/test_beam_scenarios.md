# test_beam_scenarios

`test/scenarios/test_beam_scenarios.gd` · extends [ScenarioTest](ScenarioTest.md)

The Drill's beam as it is drawn (user, 2026-12-28, #28): one continuous beam, not a line that flashes with the damage pulses, and gone at once when there is nothing to hold it on.

## Constants

- `TARGET_AT: Vector2 = Vector2(28, 0)`: A big body 8 px from the Drill: its near edge leaves a stretch of open beam to look at.
- `TOUGH_LEVEL: int = 400`: Tough enough to live through a test.

Also: `DRILL_AT: Vector2 = Vector2(20, 0)`

## Methods

- `test_the_beam_stays_lit_and_gets_whiter_on_one_enemy() -> void`
- `test_the_beam_stays_lit_while_it_digs() -> void`
- `test_the_beam_goes_out_the_tick_its_target_dies() -> void`
- `test_the_beam_goes_out_when_the_drill_runs_dry() -> void`
- `test_the_beam_goes_out_while_the_drill_is_dark() -> void`

## Private methods

`_beam`, `_holes`, `_watch`, `_drill_on_target`

## Uses

[BuildingCatalog](BuildingCatalog.md), [BuildingLayout](BuildingLayout.md), [ElementCatalog](ElementCatalog.md), [EnemyCatalog](EnemyCatalog.md), [PixelMaterial](PixelMaterial.md), [ScenarioTest](ScenarioTest.md)
