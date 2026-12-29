class_name MilestonePopup
extends PanelContainer
## Says that a milestone was reached and what it gave: a small banner under the time controls
## that fades in, stays a moment and fades out by itself. It never takes a click, so it can't get
## in the way of a fight. Several at once show one after another. Runs on real time, so game
## speed and pause don't change it.

@export var fade_in_seconds: float = 0.25
## How long it stays; the shorter time while more are waiting.
@export var hold_seconds: float = 5.0
@export var hold_seconds_waiting: float = 2.0
@export var fade_out_seconds: float = 0.6

var _waiting: Array[MilestoneCatalog.Milestone] = []

@onready var icon: TextureRect = %Icon
@onready var title_label: Label = %TitleLabel
@onready var reward_label: Label = %RewardLabel


func _ready() -> void:
	hide()


func show_milestone(milestone: MilestoneCatalog.Milestone) -> void:
	_waiting.append(milestone)
	if not visible:
		_show_next()


func _show_next() -> void:
	if _waiting.is_empty():
		hide()
		return
	var milestone: MilestoneCatalog.Milestone = _waiting.pop_front()
	icon.texture = UiContent.milestone_icon(milestone, 4)
	title_label.text = "Milestone: %s worth of kills" % UiContent.short_number(milestone.worth)
	title_label.add_theme_color_override(&"font_color", MilestoneCatalog.RARITY_COLORS[milestone.rarity])
	reward_label.text = UiContent.milestone_reward(milestone)
	modulate.a = 0.0
	show()
	var tween: Tween = create_tween().set_ignore_time_scale(true)
	tween.tween_property(self, ^"modulate:a", 1.0, fade_in_seconds)
	tween.tween_interval(hold_seconds if _waiting.is_empty() else hold_seconds_waiting)
	tween.tween_property(self, ^"modulate:a", 0.0, fade_out_seconds)
	tween.tween_callback(_show_next)
