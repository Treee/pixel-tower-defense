# MilestonePopup

`game/ui/hud/milestone_popup.gd` · extends `PanelContainer`

Says that a milestone was reached and what it gave: a small banner under the time controls that fades in, stays a moment and fades out by itself. It never takes a click, so it can't get in the way of a fight. Several at once show one after another. Runs on real time, so game speed and pause don't change it.

## Properties

- `@export fade_in_seconds: float = 0.25`
- `@export hold_seconds: float = 5.0`: How long it stays; the shorter time while more are waiting.
- `@export hold_seconds_waiting: float = 2.0`
- `@export fade_out_seconds: float = 0.6`
- `@onready icon: TextureRect = %Icon`
- `@onready title_label: Label = %TitleLabel`
- `@onready reward_label: Label = %RewardLabel`

## Methods

- `show_milestone(milestone: MilestoneCatalog.Milestone) -> void`

## Private methods

`_ready`, `_show_next`

## In scenes and resources

- `game/ui/hud/milestone_popup.tscn` node `.` (PanelContainer)

## Uses

[MilestoneCatalog](MilestoneCatalog.md), [UiContent](UiContent.md)

## Used by

[FloatingHud](FloatingHud.md)

## Tested by

[test_milestones](test_milestones.md)
