class_name ManagementGrid
extends PanelContainer
## The bottom-right 3×2 grid of buttons that open the management windows: Build (catalog),
## Blueprints, Upgrades / Statistics, Resources, Overlays. A button stays pressed while its
## window is open. Small badges give live status without changing a button's size: how many
## upgrades can be bought now, and a dot when a store is nearly full (amber) or losing income
## (red). Blueprints is a placeholder until it is built.

signal build_pressed
signal upgrades_pressed
signal resources_pressed
signal statistics_pressed
signal overlays_pressed

@onready var build_button: Button = %BuildButton
@onready var blueprints_button: Button = %BlueprintsButton
@onready var upgrades_button: Button = %UpgradesButton
@onready var statistics_button: Button = %StatisticsButton
@onready var resources_button: Button = %ResourcesButton
@onready var overlays_button: Button = %OverlaysButton
@onready var upgrades_badge: Label = %UpgradesBadge
@onready var resources_dot: ColorRect = %ResourcesDot


func _ready() -> void:
	build_button.icon = UiIcons.symbol(&"build")
	blueprints_button.icon = UiIcons.symbol(&"blueprints")
	upgrades_button.icon = UiIcons.symbol(&"upgrade")
	statistics_button.icon = UiIcons.symbol(&"stats")
	resources_button.icon = UiIcons.symbol(&"resources")
	overlays_button.icon = UiIcons.symbol(&"overlays")
	build_button.pressed.connect(build_pressed.emit)
	upgrades_button.pressed.connect(upgrades_pressed.emit)
	resources_button.pressed.connect(resources_pressed.emit)
	statistics_button.pressed.connect(statistics_pressed.emit)
	overlays_button.pressed.connect(overlays_pressed.emit)
	# A small amber pill on the button's corner, dark text, so it reads over the label.
	var pill: StyleBoxFlat = StyleBoxFlat.new()
	pill.bg_color = get_theme_color(&"selection", &"UiTokens")
	pill.set_corner_radius_all(6)
	pill.content_margin_left = 4.0
	pill.content_margin_right = 4.0
	upgrades_badge.add_theme_stylebox_override(&"normal", pill)
	upgrades_badge.add_theme_color_override(&"font_color", get_theme_color(&"recessed", &"UiTokens"))
	show_affordable_upgrades(0)
	show_storage_pressure(false, false)


## Keeps each button pressed while its window is open.
func show_open(build: bool, upgrades: bool, resources: bool, statistics: bool = false, overlays: bool = false) -> void:
	overlays_button.set_pressed_no_signal(overlays)
	build_button.set_pressed_no_signal(build)
	statistics_button.set_pressed_no_signal(statistics)
	upgrades_button.set_pressed_no_signal(upgrades)
	resources_button.set_pressed_no_signal(resources)


func show_affordable_upgrades(count: int) -> void:
	upgrades_badge.text = str(count)
	upgrades_badge.visible = count > 0
	upgrades_button.tooltip_text = "Global upgrades for this run (U)" + (
		"\n%d can be bought now" % count if count > 0 else "")


## [param nearly_full]: a store that loses income past its cap is nearly full; [param losing]:
## income is being lost at a cap now.
func show_storage_pressure(nearly_full: bool, losing: bool) -> void:
	resources_dot.visible = nearly_full or losing
	resources_dot.color = get_theme_color(&"danger" if losing else &"warning", &"UiTokens")
	var tip: String = "All resources, and which show in the HUD (O)"
	if losing:
		tip += "\nA store is full: income is being lost"
	elif nearly_full:
		tip += "\nA store is nearly full"
	resources_button.tooltip_text = tip
