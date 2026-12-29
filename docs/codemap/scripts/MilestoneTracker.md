# MilestoneTracker

`game/ui/hud/milestone_tracker.gd` · extends `PanelContainer`

Top left, under the core and resources: enemies killed over all runs, and how close the next milestone is (MilestoneCatalog). Milestones count worth, not kills, so the tooltip gives both. Below them the tech points to spend, a button that opens the tech tree. Dimmed when this run no longer counts. Hidden until the first show_totals.

## Signals

- `tech_pressed`: The player clicked the tech points.

## Properties

- `@onready kills_icon: TextureRect = %KillsIcon`
- `@onready kills_label: Label = %KillsLabel`
- `@onready next_icon: TextureRect = %NextIcon`
- `@onready next_label: Label = %NextLabel`
- `@onready next_bar: ProgressBar = %NextBar`
- `@onready tech_button: Button = %TechButton`

## Constants

- `NOT_COUNTING: float = 0.5`: How see-through it is in a run that doesn't count.

## Methods

- `show_tech(points: int, affordable: int) -> void`: *points* tech points to spend, and how many tracks they can buy a level of now.
- `show_totals(kills: int, worth: float, kill_worth: float, counting: bool) -> void`: *kills* and *worth* over all runs, what one kill is worth now (*kill_worth*) and whether this run still counts (*counting*).

## Private methods

`_ready`

## In scenes and resources

- `game/ui/hud/milestone_tracker.tscn` node `.` (PanelContainer)

## Uses

[MilestoneCatalog](MilestoneCatalog.md), [UiContent](UiContent.md), [UiIcons](UiIcons.md)

## Used by

[FloatingHud](FloatingHud.md)

## Tested by

[test_milestones](test_milestones.md), [test_tech_tree](test_tech_tree.md)
