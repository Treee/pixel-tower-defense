class_name MilestoneTracker
extends PanelContainer
## Top left, under the core and resources: enemies killed over all runs, and how close the next
## milestone is (MilestoneCatalog). Milestones count worth, not kills, so the tooltip gives both.
## Below them the tech points to spend, a button that opens the tech tree.
## Dimmed when this run no longer counts. Hidden until the first show_totals.

## The player clicked the tech points.
signal tech_pressed

## How see-through it is in a run that doesn't count.
const NOT_COUNTING: float = 0.5

@onready var kills_icon: TextureRect = %KillsIcon
@onready var kills_label: Label = %KillsLabel
@onready var next_icon: TextureRect = %NextIcon
@onready var next_label: Label = %NextLabel
@onready var next_bar: ProgressBar = %NextBar
@onready var tech_button: Button = %TechButton


func _ready() -> void:
	hide()
	kills_icon.texture = UiIcons.symbol(&"kills", 2, get_theme_color(&"secondary_text", &"UiTokens"))
	tech_button.pressed.connect(tech_pressed.emit)


## [param points] tech points to spend, and how many tracks they can buy a level of now.
func show_tech(points: int, affordable: int) -> void:
	tech_button.show()
	tech_button.text = "%s tech points" % UiContent.short_number(points)
	var color: Color = get_theme_color(&"selection" if affordable > 0 else &"secondary_text", &"UiTokens")
	tech_button.icon = UiIcons.symbol(&"tech", 2, color)
	tech_button.tooltip_text = "Tech tree: levels that stay for every run (T)" + (
		"\n%d can be bought now" % affordable if affordable > 0 else "")


## [param kills] and [param worth] over all runs, what one kill is worth now
## ([param kill_worth]) and whether this run still counts ([param counting]).
func show_totals(kills: int, worth: float, kill_worth: float, counting: bool) -> void:
	show()
	modulate.a = 1.0 if counting else NOT_COUNTING
	kills_label.text = UiContent.grouped_number(kills)
	var lines: PackedStringArray = [
		"Enemies killed over all runs: %s" % UiContent.grouped_number(kills),
		"Their worth: %s (a kill is worth %s now)" % [UiContent.grouped_number(floori(worth)),
			String.num(kill_worth, 2).trim_suffix(".0")]]
	var next: MilestoneCatalog.Milestone = MilestoneCatalog.next_after(worth)
	next_bar.value = MilestoneCatalog.progress(worth)
	next_icon.visible = next != null
	if next == null:
		next_label.text = "All reached"
		lines.append("Every milestone is reached")
	else:
		next_icon.texture = UiContent.milestone_icon(next, 2)
		next_label.text = "%s / %s" % [UiContent.short_number(worth), UiContent.short_number(next.worth)]
		lines.append("Next milestone at %s worth: %s" % [UiContent.grouped_number(int(next.worth)),
			UiContent.milestone_reward(next)])
	if not counting:
		lines.append("This run doesn't count: a cheat or sandbox tool was used")
	tooltip_text = "\n".join(lines)
