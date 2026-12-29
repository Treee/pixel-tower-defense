extends GutTest
## The floating HUD's modules: what each shows for the state it's given.

const CORE_RESOURCES: PackedScene = preload("res://game/ui/hud/core_resources.tscn")
const QUICKBAR: PackedScene = preload("res://game/ui/hud/quickbar.tscn")
const TIME_MODULE: PackedScene = preload("res://game/ui/hud/time_module.tscn")


func _fill_color(module: CoreResources, resource: int) -> Color:
	var gauge: ResourceGauge = module.resource_rows.get_child(resource) as ResourceGauge
	return (gauge.gauge.get_theme_stylebox(&"fill") as StyleBoxFlat).bg_color


func _module() -> CoreResources:
	var module: CoreResources = CORE_RESOURCES.instantiate()
	add_child_autofree(module)
	return module


func test_content_rules_for_caps() -> void:
	assert_true(UiContent.is_capped(ResourceCatalog.RUBBLE))
	assert_true(UiContent.warns_when_full(ResourceCatalog.RUBBLE))
	assert_true(UiContent.is_capped(ResourceCatalog.POWER))
	assert_false(UiContent.warns_when_full(ResourceCatalog.POWER), "a full pool loses nothing")
	assert_false(UiContent.is_capped(ResourceCatalog.ESSENCE), "essence has no storage track")


func test_a_gauge_per_resource() -> void:
	var module: CoreResources = _module()
	assert_eq(module.resource_rows.get_child_count(), ResourceCatalog.count())


func test_rubble_gauge_warns_near_the_cap_and_when_losing() -> void:
	var module: CoreResources = _module()
	var warning: Color = module.get_theme_color(&"warning", &"UiTokens")
	var danger: Color = module.get_theme_color(&"danger", &"UiTokens")
	module.show_resource(ResourceCatalog.RUBBLE, 500, 1500, {}, 0.0, 0.0, PackedStringArray())
	assert_eq(_fill_color(module, ResourceCatalog.RUBBLE), ResourceCatalog.COLORS[ResourceCatalog.RUBBLE])
	module.show_resource(ResourceCatalog.RUBBLE, 1400, 1500, {}, 0.0, 0.0, PackedStringArray())
	assert_eq(_fill_color(module, ResourceCatalog.RUBBLE), warning, "nearly full")
	module.show_resource(ResourceCatalog.RUBBLE, 1500, 1500, {RunState.LOST: -3.0}, 0.0, 0.0, PackedStringArray())
	assert_eq(_fill_color(module, ResourceCatalog.RUBBLE), danger, "income lost at the cap")
	assert_string_contains((module.resource_rows.get_child(ResourceCatalog.RUBBLE) as Control).tooltip_text, "being lost")


func test_a_full_power_pool_stays_its_own_color() -> void:
	var module: CoreResources = _module()
	module.show_resource(ResourceCatalog.POWER, 100, 100, {}, 0.0, 0.0, PackedStringArray())
	assert_eq(_fill_color(module, ResourceCatalog.POWER), ResourceCatalog.COLORS[ResourceCatalog.POWER])


func test_uncapped_resources_show_no_gauge_or_cap() -> void:
	var module: CoreResources = _module()
	module.show_resource(ResourceCatalog.ESSENCE, 12, 99999, {}, 0.0, 0.0, PackedStringArray())
	var gauge: ResourceGauge = module.resource_rows.get_child(ResourceCatalog.ESSENCE) as ResourceGauge
	assert_eq(gauge.gauge.modulate.a, 0.0)
	assert_eq(gauge.amount_label.text, "12")
	assert_false(gauge.tooltip_text.contains("99999"), "no fake maximum")


func test_quickbar_row_one_has_every_tool_in_key_order() -> void:
	var bar: Quickbar = QUICKBAR.instantiate()
	add_child_autofree(bar)
	var first: QuickbarSlot = bar.slot_at(0, 0)
	assert_eq(first.tool_id, BuildController.TOOL_ORDER[0])
	assert_eq(first.key_label.text, "1")
	assert_eq(bar.slot_at(1, 0).tool_id, BuildController.TOOL_ORDER[QuickbarLayout.ROW_SIZE], "row 2 goes on with the rest")
	assert_eq(bar.slot_at(1, 0).key_label.text, "", "keys only on the active row")


func test_quickbar_selection_locks_and_prices() -> void:
	var bar: Quickbar = QUICKBAR.instantiate()
	add_child_autofree(bar)
	var rail: QuickbarSlot = bar.slot_at(0, BuildController.TOOL_ORDER.find(BuildingCatalog.RAIL))
	bar.select_tool(BuildingCatalog.RAIL)
	assert_true(rail.button_pressed)
	bar.select_tool(BuildController.TOOL_NONE)
	assert_false(rail.button_pressed)
	bar.set_tool_locked(BuildingCatalog.RAIL, true)
	assert_true(rail.disabled)
	assert_string_contains(rail.tooltip_text, "Locked")
	bar.set_budget(5)
	assert_eq(rail.price_label.get_theme_color(&"font_color"), rail.get_theme_color(&"danger", &"UiTokens"), "can't afford 25")
	bar.show_tool_cost(BuildingCatalog.GENERATOR, 140)
	var generator: QuickbarSlot = bar.slot_at(0, BuildController.TOOL_ORDER.find(BuildingCatalog.GENERATOR))
	assert_eq(generator.price_label.text, "140")
	assert_string_contains(generator.tooltip_text, "140 rubble")


func test_time_module_shows_the_break_then_the_wave() -> void:
	var module: TimeModule = TIME_MODULE.instantiate()
	add_child_autofree(module)
	module.show_break(3, 12.0)
	assert_eq(module.wave_label.text, "Wave 3")
	assert_eq(module.state_label.text, "in 12 s")
	assert_true(module.next_wave_button.visible)
	module.show_wave(3)
	module.set_enemies(40)
	assert_eq(module.state_label.text, "40 left")
	assert_false(module.next_wave_button.visible)
