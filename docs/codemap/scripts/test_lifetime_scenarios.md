# test_lifetime_scenarios

`test/scenarios/test_lifetime_scenarios.gd` · extends [ScenarioTest](ScenarioTest.md)

The player's lifetime totals (LifetimeProgress) and test runs: kills made here must not reach them.

## Methods

- `test_kills_in_a_test_run_stay_out_of_the_players_totals() -> void`
- `test_reaching_a_milestone_mid_run_frees_its_turret_at_once() -> void`
- `test_a_run_starts_with_the_turrets_its_milestones_gave() -> void`
- `test_tech_levels_work_at_once_and_in_the_next_run() -> void`
- `test_damage_tech_makes_a_riveter_hit_harder() -> void`

## Private methods

`_first_hit`

## Uses

[BuildingCatalog](BuildingCatalog.md), [EnemyCatalog](EnemyCatalog.md), [EnemyVariant](EnemyVariant.md), [LifetimeProgress](LifetimeProgress.md), [Main](Main.md), [ResourceCatalog](ResourceCatalog.md), [ScenarioTest](ScenarioTest.md), [TechCatalog](TechCatalog.md)
