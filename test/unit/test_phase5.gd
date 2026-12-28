extends GutTest
## Phase 5 of the UI: the quickbar's rows and layout, number keys by slot, the pipette, the
## minimap's mapping, and the statistics tables.

const AT: Vector2 = Vector2(76, 64)

var _state: RunState
var _buildings: Buildings


func before_each() -> void:
	_state = autofree(RunState.new())
	_state.reset()
	_buildings = autofree(Buildings.new())
	_buildings.setup(_state, Vector2(64, 64), 4.0)


func _built(kind: int, at: Vector2 = AT) -> int:
	var slot: int = _buildings.buy(at, kind)
	_buildings.debug_complete(slot)
	return slot


func _key(action: StringName) -> InputEventAction:
	var event: InputEventAction = InputEventAction.new()
	event.action = action
	event.pressed = true
	return event


# --- Quickbar layout ---

func test_default_layout_row_one_has_every_tool() -> void:
	var layout: QuickbarLayout = QuickbarLayout.new()
	var count: int = BuildController.TOOL_ORDER.size()
	assert_eq(layout.active_tools().slice(0, count), BuildController.TOOL_ORDER)
	for index: int in range(count, QuickbarLayout.ROW_SIZE):
		assert_eq(layout.tool_at(0, index), QuickbarLayout.EMPTY, "slots past the tools start empty")
	assert_eq(layout.tool_at(1, 3), QuickbarLayout.EMPTY)


func test_swap_and_rows() -> void:
	var layout: QuickbarLayout = QuickbarLayout.new()
	layout.swap(0, 0, 1, 2)
	assert_eq(layout.tool_at(1, 2), BuildController.TOOL_ORDER[0])
	assert_eq(layout.tool_at(0, 0), QuickbarLayout.EMPTY, "swapped with the empty slot")
	layout.next_row()
	assert_eq(layout.active_row, 1)
	assert_eq(layout.active_tools()[2], BuildController.TOOL_ORDER[0])
	layout.next_row()
	assert_eq(layout.active_row, 0, "wraps")


func test_layout_is_kept_by_name() -> void:
	var layout: QuickbarLayout = QuickbarLayout.new()
	layout.set_tool(1, 0, BuildingCatalog.MORTAR)
	var saved: Array[PackedStringArray] = layout.to_names()
	assert_eq(saved[1][0], "Charge")
	assert_eq(saved[1][1], "")
	var loaded: QuickbarLayout = QuickbarLayout.new()
	loaded.from_names(saved)
	assert_eq(loaded.rows, layout.rows)
	loaded.from_names([PackedStringArray(["Gone", "Gun"])])
	assert_eq(loaded.tool_at(0, 0), QuickbarLayout.EMPTY, "unknown names become empty")
	assert_eq(loaded.tool_at(0, 1), BuildingCatalog.GUN, "names from before the roster rename still load")
	assert_eq(loaded.tool_at(0, 2), BuildController.TOOL_ORDER[2], "missing slots keep their default")


func test_quickbar_drop_swap_clear_and_rows() -> void:
	var bar: Quickbar = add_child_autofree(preload("res://game/ui/hud/quickbar.tscn").instantiate())
	watch_signals(bar)
	bar._on_dropped(1, 4, {QuickbarSlot.DRAG_KEY: BuildingCatalog.FLAME})
	assert_eq(bar.slot_at(1, 4).tool_id, BuildingCatalog.FLAME, "from the catalog")
	bar._on_dropped(1, 5, {QuickbarSlot.DRAG_KEY: BuildingCatalog.FLAME, "row": 1, "index": 4})
	assert_eq(bar.slot_at(1, 5).tool_id, BuildingCatalog.FLAME, "moved within the bar")
	assert_eq(bar.slot_at(1, 4).tool_id, QuickbarLayout.EMPTY)
	bar._on_cleared(1, 5)
	assert_eq(bar.slot_at(1, 5).tool_id, QuickbarLayout.EMPTY)
	assert_signal_emit_count(bar, "edited", 3)
	bar.next_row()
	assert_eq(bar.slot_at(1, 0).key_label.text, "1", "row 2 now has the keys")
	assert_eq(bar.slot_at(0, 0).key_label.text, "")
	assert_signal_emitted(bar, "layout_changed")


func test_every_tool_can_be_put_on_the_quickbar() -> void:
	var catalog: BuildCatalog = add_child_autofree(preload("res://game/ui/build_catalog.tscn").instantiate())
	var bar: Quickbar = add_child_autofree(preload("res://game/ui/hud/quickbar.tscn").instantiate())
	watch_signals(bar)
	for kind: int in BuildingCatalog.NAMES.size():
		assert_has(UiContent.tool_ids(), kind, "%s is in the build catalog" % BuildingCatalog.NAMES[kind])
	for tool_id: int in UiContent.tool_ids():
		var label: String = UiContent.tool_name(tool_id)
		var slot: QuickbarSlot = bar.slot_at(1, 3)
		assert_true(catalog._tiles.has(tool_id), label + " has a catalog tile to drag")
		# What BuildCatalog._drag_tile hands over (Godot only allows its preview in a real drag).
		var data: Dictionary = {QuickbarSlot.DRAG_KEY: tool_id}
		assert_true(slot._can_drop_data(Vector2.ZERO, data), label + " can be dropped")
		slot._drop_data(Vector2.ZERO, data)
		assert_eq(slot.tool_id, tool_id, label + " sits in the slot")
		var loaded: QuickbarLayout = QuickbarLayout.new()
		loaded.from_names(bar.names())
		assert_eq(loaded.tool_at(1, 3), tool_id, label + " is still there after saving and loading")
		slot.pressed.emit()
		assert_signal_emitted_with_parameters(bar, "tool_selected", [tool_id])


func test_slot_drag_data() -> void:
	var bar: Quickbar = add_child_autofree(preload("res://game/ui/hud/quickbar.tscn").instantiate())
	var slot: QuickbarSlot = bar.slot_at(0, 1)
	assert_true(slot._can_drop_data(Vector2.ZERO, {QuickbarSlot.DRAG_KEY: BuildingCatalog.GUN}))
	assert_false(slot._can_drop_data(Vector2.ZERO, "text"))
	assert_null(bar.slot_at(1, 0)._get_drag_data(Vector2.ZERO), "an empty slot drags nothing")


# --- Keys and pipette ---

func test_number_keys_pick_the_active_rows_slots() -> void:
	var controller: BuildController = add_child_autofree(BuildController.new())
	controller.setup(_state, _buildings, _actions(), 128)
	var tools: Array[int] = []
	tools.resize(QuickbarLayout.ROW_SIZE)
	tools.fill(BuildController.TOOL_NONE)
	tools[0] = BuildingCatalog.TRANSMITTER
	controller.set_slot_tools(tools)
	controller._unhandled_input(_key(&"quickbar_1")) # The first number key.
	assert_eq(controller.tool, BuildingCatalog.TRANSMITTER)
	controller._unhandled_input(_key(&"quickbar_2"))
	assert_eq(controller.tool, BuildingCatalog.TRANSMITTER, "an empty slot changes nothing")


func test_pipette_picks_the_hovered_building() -> void:
	var controller: BuildController = add_child_autofree(BuildController.new())
	controller.setup(_state, _buildings, _actions(), 128)
	_built(BuildingCatalog.GENERATOR)
	controller._mouse_screen = AT # No camera in tests: screen = world.
	controller.pipette()
	assert_eq(controller.tool, BuildingCatalog.GENERATOR)
	controller._mouse_screen = AT + Vector2(30, 30)
	controller.pipette()
	assert_eq(controller.tool, BuildController.TOOL_NONE, "nothing under the mouse drops the tool")


# --- Minimap ---

func test_minimap_maps_world_and_back() -> void:
	var map: Minimap = add_child_autofree(preload("res://game/ui/hud/minimap.tscn").instantiate())
	map.setup(null, 512)
	map.picture.size = Vector2(160, 160)
	assert_eq(map.to_map(Vector2(256, 256)), Vector2(80, 80))
	assert_eq(map.to_world(Vector2(40, 160)), Vector2(128, 512))
	assert_eq(map.to_world(Vector2(-10, 400)), Vector2(0, 512), "clamped to the world")


# --- Statistics ---

func test_wave_rows_newest_first() -> void:
	var wave_log: WaveLog = WaveLog.new()
	for wave: int in [1, 2, 3]:
		wave_log.begin(WavePlan.new(wave, [wave * 10, 0, 0, 0] as Array[int]))
		wave_log.add_kills(wave)
	wave_log.finish(30.0, 8, [8, 0, 0, 0, 0] as Array[int])
	var rows: Array[PackedStringArray] = StatisticsText.wave_rows(wave_log.records, 2)
	assert_eq(rows.size(), 2)
	assert_eq(rows[0][0], "3")
	assert_eq(rows[0][1], "30")
	assert_eq(rows[0][3], "3", "kills")
	assert_eq(rows[0][11], "30 s")
	assert_eq(rows[1][11], "fighting", "the older record never got its end in this test")
	assert_eq(rows[0].size(), StatisticsText.WAVE_HEADERS.size())


func test_economy_rows_list_sources_by_size() -> void:
	var rows: Array[PackedStringArray] = StatisticsText.economy_rows("Rubble", 120, 500, true,
		{"Transmitters": 4.0, "Placing": -2.5, "Tiny": 0.01}, 1.5)
	assert_eq(rows[0], PackedStringArray(["Rubble", "120 / 500", "net +1.5/s"]))
	assert_eq(rows.size(), 3, "rates under 0.05 are left out")
	assert_eq(rows[1][1], "Transmitters")
	assert_eq(rows[2][2], "-2.5/s")


func test_network_stats_and_rows() -> void:
	_built(BuildingCatalog.GUN)
	_buildings.buy(AT + Vector2(10, 0), BuildingCatalog.GUN)
	for i: int in 3:
		_buildings._process(0.1) # The built gun refills from the pool, the core helps build the blueprint.
	var stats: Dictionary = _buildings.network_stats()
	assert_eq(stats["built"][BuildingCatalog.GUN], 1)
	assert_eq(stats["blueprints"], 1)
	var busiest: Array = stats["busiest"]
	assert_eq(busiest.size(), 1, "the core works on the blueprint")
	assert_true(busiest[0]["from"] == "Core" or busiest[0]["to"] == "Core")
	var rows: Array[PackedStringArray] = StatisticsText.network_rows(stats)
	assert_eq(rows[0], PackedStringArray(["Riveter", "1"]))
	assert_true(rows.any(func(row: PackedStringArray) -> bool: return row[0] == "Busiest links"))


# The player's actions over this test's state and buildings (the controller acts through them).
func _actions() -> PlayerActions:
	var actions: PlayerActions = autofree(PlayerActions.new())
	actions.setup(_state, _buildings, 128)
	return actions
