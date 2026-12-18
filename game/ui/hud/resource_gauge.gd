class_name ResourceGauge
extends HBoxContainer
## One resource in the HUD: icon, amount and a storage gauge. The gauge is the resource's
## color, amber when a store that loses income past its cap is nearly full, and red while
## income is actually being lost. Uncapped resources show no gauge. The tooltip carries the
## details (cap, rates, sources and limits).

var resource: int = -1
var _fill: StyleBoxFlat

@onready var icon: TextureRect = %Icon
@onready var amount_label: Label = %AmountLabel
@onready var gauge: ProgressBar = %Gauge


## Shows [param resource_id] (a ResourceCatalog id).
func setup(resource_id: int) -> void:
	resource = resource_id
	name = UiContent.resource_name(resource) + "Gauge"
	icon.texture = UiContent.resource_icon(resource)
	# Each gauge owns its fill, so its color can change on its own.
	_fill = (get_theme_stylebox(&"fill", &"ProgressBar") as StyleBoxFlat).duplicate()
	gauge.add_theme_stylebox_override(&"fill", _fill)
	gauge.modulate.a = 1.0 if UiContent.is_capped(resource) else 0.0 # Keeps the row's width.
	show_amount(0, 0, false)


## [param losing]: income is being lost at the cap right now.
func show_amount(amount: int, cap: int, losing: bool) -> void:
	amount_label.text = str(amount)
	if not UiContent.is_capped(resource) or cap <= 0:
		return
	gauge.max_value = cap
	gauge.value = amount
	var color: Color = UiContent.resource_color(resource)
	if UiContent.warns_when_full(resource):
		if losing:
			color = get_theme_color(&"danger", &"UiTokens")
		elif amount >= cap * UiContent.NEAR_FULL:
			color = get_theme_color(&"warning", &"UiTokens")
	_fill.bg_color = color
