class_name StatList
extends GridContainer
## Label/value pairs in two columns (the inspector's stats). Reuses its labels, so updating it
## every frame creates no nodes.


func show_rows(rows: Array[PackedStringArray]) -> void:
	var needed: int = rows.size() * 2
	while get_child_count() < needed:
		var label: Label = Label.new()
		label.add_theme_font_size_override(&"font_size", 12)
		if get_child_count() % 2 == 0:
			label.add_theme_color_override(&"font_color", get_theme_color(&"secondary_text", &"UiTokens"))
		add_child(label)
	for i: int in get_child_count():
		var label: Label = get_child(i) as Label
		label.visible = i < needed
		if label.visible:
			label.text = rows[i >> 1][i & 1] # Row i / 2, column i % 2.
	visible = needed > 0
