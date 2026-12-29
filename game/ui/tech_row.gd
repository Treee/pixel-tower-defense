class_name TechRow
extends HBoxContainer
## One track in the tech window: name and what it does, level, effect now → next, and a buy button
## with the price in tech points.

signal buy_pressed(track: TechCatalog.Track)

var track: TechCatalog.Track = TechCatalog.Track.DAMAGE

@onready var name_label: Label = %NameLabel
@onready var description_label: Label = %DescriptionLabel
@onready var level_label: Label = %LevelLabel
@onready var effect_label: Label = %EffectLabel
@onready var buy_button: Button = %BuyButton


func setup(track_id: TechCatalog.Track) -> void:
	track = track_id
	name = TechCatalog.KEYS[track].capitalize()
	name_label.text = TechCatalog.NAMES[track]
	description_label.text = TechCatalog.DESCRIPTIONS[track]
	buy_button.pressed.connect(func() -> void: buy_pressed.emit(track))


## The track at [param level] with [param points] tech points to spend.
func show_state(level: int, points: int) -> void:
	var maxed: bool = TechCatalog.is_maxed(level)
	var now: String = TechCatalog.effect_text(track, level)
	level_label.text = "%d/%d" % [level, TechCatalog.max_level()]
	effect_label.text = now if maxed else "%s → %s" % [now, TechCatalog.effect_text(track, level + 1)]
	buy_button.remove_theme_color_override(&"font_disabled_color")
	if maxed:
		buy_button.text = "Max"
		buy_button.icon = null
		buy_button.disabled = true
		buy_button.tooltip_text = "Every level there is for now"
		return
	var cost: int = TechCatalog.cost(track, level)
	buy_button.text = UiContent.grouped_number(cost)
	buy_button.icon = UiIcons.symbol(&"tech", 2)
	buy_button.disabled = points < cost
	buy_button.tooltip_text = "Costs %s tech points" % UiContent.grouped_number(cost)
	if points < cost:
		buy_button.add_theme_color_override(&"font_disabled_color", get_theme_color(&"danger", &"UiTokens"))
		buy_button.tooltip_text += ": %s more to earn" % UiContent.grouped_number(cost - points)
	elif track == TechCatalog.Track.START:
		buy_button.tooltip_text += ". Works from the next run on"
