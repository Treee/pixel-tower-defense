class_name UpgradeRow
extends HBoxContainer
## One upgrade track in the upgrades drawer: name, level, effect now → next, and a buy button
## with the price in its currency. When it can't be bought the button says why (short of the
## currency, needs storage, locked, maxed).

signal buy_pressed(track: int)

var track: int = -1

@onready var name_label: Label = %NameLabel
@onready var level_label: Label = %LevelLabel
@onready var effect_label: Label = %EffectLabel
@onready var buy_button: Button = %BuyButton


func setup(track_id: int) -> void:
	track = track_id
	name = "Track%d" % track
	# Combat rows sit under their turret's heading, so the turret's name would repeat.
	var title: String = UpgradeCatalog.NAMES[track]
	var kind: int = UpgradeCatalog.kind_of(track)
	if kind >= 0 and not UpgradeCatalog.is_unlock(track):
		title = title.trim_prefix(BuildingCatalog.NAMES[kind] + " ")
		title = title.left(1).to_upper() + title.substr(1) # "blast size" -> "Blast size"
	name_label.text = title
	buy_button.icon = UiContent.resource_icon(UpgradeCatalog.currency(track), 1)
	buy_button.pressed.connect(func() -> void: buy_pressed.emit(track))


func show_state(level: int, cost: int, state: UpgradeDrawer.State) -> void:
	var maxed: bool = state == UpgradeDrawer.State.MAXED
	level_label.text = "%d/%d" % [level, UpgradeCatalog.MAX_LEVELS[track]]
	level_label.visible = not UpgradeCatalog.is_unlock(track)
	var now: String = UpgradeCatalog.effect_text(track, level)
	effect_label.text = now if maxed or UpgradeCatalog.is_unlock(track) \
		else "%s → %s" % [now, UpgradeCatalog.effect_text(track, level + 1)]
	var currency: int = UpgradeCatalog.currency(track)
	var reason: String = ""
	buy_button.disabled = state != UpgradeDrawer.State.AVAILABLE
	buy_button.remove_theme_color_override(&"font_disabled_color")
	match state:
		UpgradeDrawer.State.MAXED:
			buy_button.text = "Max"
			buy_button.icon = null
		UpgradeDrawer.State.LOCKED:
			buy_button.text = "Locked"
			reason = "Needs %s first." % UpgradeCatalog.NAMES[UpgradeCatalog.required_unlock(track)]
		UpgradeDrawer.State.NEEDS_STORAGE:
			buy_button.text = "Storage"
			reason = "Costs %d %s, more than the core can hold: upgrade %s storage first." % [
				cost, UiContent.resource_name(currency).to_lower(), UiContent.resource_name(currency)]
		UpgradeDrawer.State.SHORT:
			buy_button.text = str(cost)
			buy_button.add_theme_color_override(&"font_disabled_color", get_theme_color(&"danger", &"UiTokens"))
			reason = "Costs %d %s." % [cost, UiContent.resource_name(currency).to_lower()]
		_:
			buy_button.text = str(cost)
			reason = "Costs %d %s." % [cost, UiContent.resource_name(currency).to_lower()]
	tooltip_text = "%s\n%s\nLevel %d of %d: %s\n%s" % [UpgradeCatalog.NAMES[track], UpgradeCatalog.DESCRIPTIONS[track],
		level, UpgradeCatalog.MAX_LEVELS[track], now, reason]
	buy_button.tooltip_text = tooltip_text
