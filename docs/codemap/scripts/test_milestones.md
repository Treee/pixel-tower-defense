# test_milestones

`test/unit/test_milestones.gd` · extends `GutTest`

The milestone ladder (MilestoneCatalog), what reaching one gives, and how the HUD tells it.

## Constants

`TRACKER: PackedScene`, `POPUP: PackedScene = preload("res://game/ui/hud/milestone_popup.tscn")`

## Methods

- `test_ladder_is_ten_a_decade_then_ten_blocks() -> void`
- `test_every_milestone_gives_a_turret_or_points() -> void`
- `test_rewards_follow_from_the_worth() -> void`
- `test_next_and_progress() -> void`
- `test_each_milestone_is_announced_once() -> void`
- `test_a_free_turret_is_unlocked_once() -> void`
- `test_the_tracker_shows_kills_and_the_next_milestone() -> void`
- `test_popups_wait_for_each_other_and_ignore_the_mouse() -> void`
- `test_numbers_for_the_hud() -> void`

## Private methods

`_long`

## Uses

[BuildingCatalog](BuildingCatalog.md), [LifetimeProgress](LifetimeProgress.md), [MilestoneCatalog](MilestoneCatalog.md), [MilestonePopup](MilestonePopup.md), [MilestoneTracker](MilestoneTracker.md), [ResourceCatalog](ResourceCatalog.md), [RunState](RunState.md), [UiContent](UiContent.md)
