class_name WaveTile
extends PanelContainer
## One wave in the wave strip, on one line: its number, then its enemies as up to two
## thumbnails (the biggest groups) and "×count" for the whole wave, or the boss and "Boss" on
## a boss wave.
## Tiles sit edge to edge in one bar: past waves are shaded, the current wave is outlined.
## Hover a thumbnail for the variant, the tile for the wave's totals, or for a finished wave
## what actually happened. Fixed width, so browsing never shifts the row.

enum State { EMPTY, DONE, ACTIVE, NEXT, PROVISIONAL, UNKNOWN }
const STATE_NAMES: Array[String] = ["", "done", "fighting", "next", "provisional", "unknown"]
const WIDTH: float = 88.0
## Vertical padding inside a tile, kept small so the strip stays low.
const PAD_Y: float = 2.0
const SHOWN: int = 2
## Thumbnails fit bodies up to this size; bigger ones (bosses) are drawn at this size.
const THUMB_BOX: int = 9

var state: State = State.EMPTY
var _style: StyleBoxFlat

@onready var number_label: Label = %NumberLabel
@onready var thumbs: HBoxContainer = %Thumbs


func _ready() -> void:
	custom_minimum_size.x = WIDTH
	_style = get_theme_stylebox(&"panel").duplicate() as StyleBoxFlat
	_style.content_margin_top = PAD_Y
	_style.content_margin_bottom = PAD_Y
	add_theme_stylebox_override(&"panel", _style)
	number_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


## Shows wave [param number] in [param state] from [param plan] (null when unknown);
## [param record] is its log for a finished wave. [param salvage_share]: debris efficiency.
## [param current]: the wave being fought, or the next one during a break (outlined).
func show_wave(number: int, tile_state: State, plan: WavePlan, record: WaveLog.Record, salvage_share: float,
		current: bool = false) -> void:
	state = tile_state
	modulate.a = 0.0 if state == State.EMPTY else 1.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE if state == State.EMPTY else Control.MOUSE_FILTER_PASS
	number_label.text = "W%d" % number if state != State.EMPTY else ""
	_paint(current)
	for child: Node in thumbs.get_children():
		if child != number_label:
			child.queue_free()
	if plan == null:
		tooltip_text = "Wave %d: not known yet" % number if state == State.UNKNOWN else ""
		if state == State.UNKNOWN:
			var mark: Label = Label.new()
			mark.text = "?"
			mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
			thumbs.add_child(mark)
		return
	var order: Array[EnemyVariant] = shown_order(plan.variants)
	if not order.is_empty() and order[0].has(EnemyVariant.BOSS):
		thumbs.add_child(_thumbnail(order[0], plan.hp_scale))
		thumbs.add_child(_caption("Boss", &"selection"))
	else:
		for i: int in mini(order.size(), SHOWN):
			thumbs.add_child(_thumbnail(order[i], plan.hp_scale))
		thumbs.add_child(_caption("×%d" % plan.total_count(), &"text"))
	tooltip_text = details(plan, record, state, salvage_share)


## The variants in the order the tile shows them: the boss first, then by count, largest first.
static func shown_order(variants: Array[EnemyVariant]) -> Array[EnemyVariant]:
	var order: Array[EnemyVariant] = variants.duplicate()
	order.sort_custom(func(a: EnemyVariant, b: EnemyVariant) -> bool:
		if a.has(EnemyVariant.BOSS) != b.has(EnemyVariant.BOSS):
			return a.has(EnemyVariant.BOSS)
		return a.count > b.count)
	return order


## The tile's tooltip: the wave's totals, where it comes from, every enemy group (count, kind,
## level, element and affixes, HP each), what it can cost and drop; for a finished wave what
## happened; provisional waves say what may still change.
static func details(plan: WavePlan, record: WaveLog.Record, tile_state: State, salvage_share: float) -> String:
	var lines: PackedStringArray = [
		"Wave %d (%s): %d enemies, %s HP in all" % [plan.wave, STATE_NAMES[tile_state], plan.total_count(),
			InspectorText.num(plan.total_hp())],
		plan.sites_text(),
		"",
	]
	for variant: EnemyVariant in shown_order(plan.variants):
		lines.append("%s  ·  %s HP each" % [variant.label(),
			InspectorText.num(variant.max_hp(plan.hp_scale))])
	lines.append("")
	lines.append("Up to %d core damage  ·  drops up to %d rubble, ore about %d" % [plan.worst_core_damage(),
		roundi(plan.total_salvage() * salvage_share), roundi(plan.expected_ore())])
	if tile_state == State.DONE and record != null:
		lines.append("Result: %d killed, core %s, %d s%s" % [record.kills,
			"untouched" if record.core_damage == 0 else "-%d HP" % record.core_damage, roundi(record.seconds),
			", %d ruins" % record.ruins if record.ruins > 0 else ""])
	elif tile_state == State.PROVISIONAL:
		lines.append("Provisional: which burrows it comes from can still change")
	return "\n".join(lines)


# Tiles share the carousel's panel: a hairline divider on the right, a dark shade over past
# waves, an outline round the current one.
func _paint(current: bool) -> void:
	_style.bg_color = Color(0, 0, 0, 0.45) if state == State.DONE else Color(0, 0, 0, 0)
	_style.set_border_width_all(0)
	if current:
		_style.border_color = get_theme_color(&"selection", &"UiTokens")
		_style.set_border_width_all(2)
	else:
		_style.border_color = get_theme_color(&"border", &"UiTokens")
		_style.border_width_right = 1
	thumbs.modulate.a = 0.55 if state == State.DONE else 1.0
	var token: StringName = &"selection" if current else &"secondary_text"
	number_label.add_theme_color_override(&"font_color", get_theme_color(token, &"UiTokens"))


func _caption(text: String, token: StringName) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.add_theme_font_size_override(&"font_size", 12)
	label.add_theme_color_override(&"font_color", get_theme_color(token, &"UiTokens"))
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _thumbnail(variant: EnemyVariant, hp_scale: float) -> Control:
	var entry: HBoxContainer = HBoxContainer.new()
	entry.add_theme_constant_override(&"separation", 1)
	entry.tooltip_text = "%s  ·  %s HP\n%s" % [variant.label(), InspectorText.num(variant.max_hp(hp_scale)),
		variant.description()]
	entry.mouse_filter = Control.MOUSE_FILTER_PASS
	var picture: TextureRect = TextureRect.new()
	picture.texture = UiIcons.enemy(variant.size, variant.color(), THUMB_BOX, 2)
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	entry.add_child(picture)
	return entry
