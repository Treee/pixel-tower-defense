class_name MeterRow
extends HBoxContainer
## One labelled bar in the inspector: health, ammo, build progress, a store, XP.

@onready var name_label: Label = %NameLabel
@onready var bar: ProgressBar = %Bar
@onready var value_label: Label = %ValueLabel


func show_meter(label: String, value: float, maximum: float, text: String) -> void:
	name_label.text = label
	bar.max_value = maximum
	bar.value = value
	value_label.text = text
