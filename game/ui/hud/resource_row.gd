class_name ResourceRow
extends HBoxContainer
## One resource in the resources drawer: a pin (show it in the HUD), icon, name, amount / cap,
## gauge and net rate. The gauge follows the same rules as the HUD's (ResourceGauge).

signal pin_toggled(resource: int, on: bool)

var resource: int = -1

@onready var pin_check: CheckBox = %PinCheck
@onready var gauge_row: ResourceGauge = %Gauge
@onready var name_label: Label = %NameLabel
@onready var cap_label: Label = %CapLabel
@onready var rate_label: Label = %RateLabel


func setup(resource_id: int, pinned: bool) -> void:
	resource = resource_id
	name = UiContent.resource_name(resource) + "Row"
	gauge_row.setup(resource)
	name_label.text = UiContent.resource_name(resource)
	pin_check.set_pressed_no_signal(pinned)
	pin_check.toggled.connect(func(on: bool) -> void: pin_toggled.emit(resource, on))


## Ticks the pin box without announcing it (the pins changed elsewhere).
func show_pinned(pinned: bool) -> void:
	pin_check.set_pressed_no_signal(pinned)


func show_amount(amount: int, cap: int, losing: bool, net: float, tooltip: String) -> void:
	gauge_row.show_amount(amount, cap, losing)
	cap_label.text = "/ %d" % cap if UiContent.is_capped(resource) else ""
	rate_label.text = "%s/s" % CoreResources.signed(net)
	tooltip_text = tooltip
