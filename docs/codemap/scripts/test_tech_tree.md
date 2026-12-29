# test_tech_tree

`test/unit/test_tech_tree.gd` · extends `GutTest`

The tech tree's tracks (TechCatalog), what they do to a run's income, damage and start, and its window. Points and saving: test_lifetime_progress.gd.

## Constants

`WINDOW: PackedScene = preload("res://game/ui/tech_window.tscn")`, `TRACKER: PackedScene`, `TEST_PATH: String = "user://test_tech_window.cfg"`

## Methods

- `after_all() -> void`
- `test_every_track_has_its_texts_and_rising_prices() -> void`
- `test_a_charge_grows_its_area_as_much_as_others_grow_damage() -> void`
- `test_damage_tech_and_upgrades_multiply() -> void`
- `test_income_tech_adds_its_share_of_pickups_and_nothing_else() -> void`
- `test_a_head_start_may_pass_the_cap() -> void`
- `test_a_run_can_skip_waves() -> void`
- `test_the_window_shows_and_sells_levels() -> void`
- `test_the_tracker_shows_points_and_opens_the_tree() -> void`

## Uses

[BuildingCatalog](BuildingCatalog.md), [Buildings](Buildings.md), [LifetimeProgress](LifetimeProgress.md), [MilestoneTracker](MilestoneTracker.md), [ResourceCatalog](ResourceCatalog.md), [RunState](RunState.md), [TechCatalog](TechCatalog.md), [TechRow](TechRow.md), [TechWindow](TechWindow.md), [UpgradeCatalog](UpgradeCatalog.md), [WaveDirector](WaveDirector.md), [WavePlan](WavePlan.md)
