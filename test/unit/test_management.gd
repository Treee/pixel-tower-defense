extends GutTest
## Phase 2 UI: the upgrades drawer's buy states and grouping, resource pins, the build catalog
## and the Hud's window rules (one drawer at a time, Escape closes the topmost).

const UPGRADE_DRAWER: PackedScene = preload("res://game/ui/hud/upgrade_drawer.tscn")
const BUILD_CATALOG: PackedScene = preload("res://game/ui/build_catalog.tscn")
const PREFS_PATH: String = "user://test_management_preferences.cfg"

var _run: RunState


func before_each() -> void:
	_run = RunState.new()
	add_child_autofree(_run)
	_run.reset()


func after_each() -> void:
	DirAccess.remove_absolute(PREFS_PATH)


func test_a_cheap_economy_track_is_available() -> void:
	_run.add(ResourceCatalog.RUBBLE, 1000)
	assert_eq(UpgradeDrawer.state_of(_run, UpgradeCatalog.TRANSMITTER_BUILD_RATE), UpgradeDrawer.State.AVAILABLE)


func test_short_of_the_currency() -> void:
	_run.spend(_run.amount_of(ResourceCatalog.RUBBLE), ResourceCatalog.RUBBLE)
	assert_eq(UpgradeDrawer.state_of(_run, UpgradeCatalog.TRANSMITTER_BUILD_RATE), UpgradeDrawer.State.SHORT)


func test_a_locked_turrets_tracks_say_locked() -> void:
	var rail_damage: int = UpgradeCatalog.combat_track(BuildingCatalog.RAIL, UpgradeCatalog.Stat.DAMAGE)
	assert_eq(UpgradeDrawer.state_of(_run, rail_damage), UpgradeDrawer.State.LOCKED)


func test_a_level_above_the_cap_needs_storage() -> void:
	# Push a track until its next level costs more than the rubble cap.
	var track: int = UpgradeCatalog.CORE_BUILD_RATE
	while UpgradeCatalog.cost(track, _run.upgrade_level(track)) <= _run.capacity_of(ResourceCatalog.RUBBLE):
		_run.add(ResourceCatalog.RUBBLE, _run.upgrade_cost(track))
		assert_true(_run.buy_upgrade(track))
	assert_eq(UpgradeDrawer.state_of(_run, track), UpgradeDrawer.State.NEEDS_STORAGE)


func test_a_bought_unlock_is_maxed() -> void:
	var unlock: int = UpgradeCatalog.unlock_track(BuildingCatalog.RAIL)
	_run.add(ResourceCatalog.ORE, 1000)
	assert_true(_run.buy_upgrade(unlock))
	assert_eq(UpgradeDrawer.state_of(_run, unlock), UpgradeDrawer.State.MAXED)


func test_every_track_is_listed_once_with_unlocks_first() -> void:
	var groups: Dictionary[String, Array] = UpgradeDrawer.grouped_tracks()
	var seen: Array[int] = []
	for group: String in groups:
		for track: int in groups[group]:
			assert_false(seen.has(track), "track %d listed twice" % track)
			seen.append(track)
	assert_eq(seen.size(), UpgradeCatalog.count())
	assert_eq(groups["Drill"][0], UpgradeCatalog.unlock_track(BuildingCatalog.RAIL))


func test_the_drawer_counts_what_can_be_bought() -> void:
	var drawer: UpgradeDrawer = UPGRADE_DRAWER.instantiate()
	add_child_autofree(drawer)
	drawer.setup(_run)
	watch_signals(drawer)
	_run.add(ResourceCatalog.RUBBLE, 100000)
	await wait_process_frames(2)
	assert_signal_emitted(drawer, "affordable_changed")
	var count: int = get_signal_parameters(drawer, "affordable_changed")[0]
	var expected: int = 0
	for track: int in UpgradeCatalog.count():
		if UpgradeDrawer.state_of(_run, track) == UpgradeDrawer.State.AVAILABLE:
			expected += 1
	assert_eq(count, expected)


func test_the_drawer_filters_by_search_and_can_buy() -> void:
	var drawer: UpgradeDrawer = UPGRADE_DRAWER.instantiate()
	add_child_autofree(drawer)
	drawer.setup(_run)
	drawer.open()
	await wait_process_frames(2)
	drawer.search.text = "magazine"
	drawer.search.text_changed.emit("magazine")
	var shown: Array[int] = []
	for child: Node in drawer.list.get_children():
		if child is UpgradeRow and (child as UpgradeRow).visible:
			shown.append((child as UpgradeRow).track)
	assert_eq(shown, [UpgradeCatalog.REFILL_RATE, UpgradeCatalog.MAGAZINE_SIZE] as Array[int],
		"names and descriptions (Refill rate fills magazines)")
	drawer.search.text = ""
	drawer.affordable_check.button_pressed = true
	for child: Node in drawer.list.get_children():
		if child is UpgradeRow and (child as UpgradeRow).visible:
			assert_eq(UpgradeDrawer.state_of(_run, (child as UpgradeRow).track), UpgradeDrawer.State.AVAILABLE)


func test_the_drawer_shows_one_tab_at_a_time() -> void:
	var drawer: UpgradeDrawer = UPGRADE_DRAWER.instantiate()
	add_child_autofree(drawer)
	drawer.setup(_run)
	drawer.open()
	await wait_process_frames(2)
	assert_eq(drawer.tabs.tab_count, 3)
	for tab: int in drawer.tabs.tab_count:
		drawer.tabs.current_tab = tab
		var shown: int = 0
		for child: Node in drawer.list.get_children():
			if child is UpgradeRow and (child as UpgradeRow).visible:
				assert_eq(UpgradeCatalog.tab_of((child as UpgradeRow).track), tab)
				shown += 1
		assert_gt(shown, 0, "tab %d lists its tracks" % tab)


func test_pins_save_by_name_and_skip_unknown_ones() -> void:
	var prefs: UiPreferences = autofree(UiPreferences.new())
	prefs.load_from(PREFS_PATH)
	assert_eq(prefs.pinned_ids().size(), ResourceCatalog.count(), "all four pinned by default")
	prefs.set_pinned(ResourceCatalog.ESSENCE, false)
	prefs.pins.append("Moonstone") # A resource from a mod that isn't loaded.
	prefs.save()
	var loaded: UiPreferences = autofree(UiPreferences.new())
	loaded.load_from(PREFS_PATH)
	assert_false(loaded.pinned_ids().has(ResourceCatalog.ESSENCE))
	assert_true(loaded.pinned_ids().has(ResourceCatalog.RUBBLE))
	assert_true(loaded.pins.has("Moonstone"), "kept for when it is back")
	assert_eq(loaded.pinned_ids().size(), ResourceCatalog.count() - 1)


func test_the_catalog_has_a_tile_per_tool_and_filters() -> void:
	var catalog: BuildCatalog = BUILD_CATALOG.instantiate()
	add_child_autofree(catalog)
	assert_eq(catalog.tiles.get_child_count(), BuildController.TOOL_ORDER.size())
	catalog.search.text = "pierce"
	catalog.search.text_changed.emit("pierce")
	var shown: PackedStringArray = []
	for tile: Node in catalog.tiles.get_children():
		if (tile as Control).visible:
			shown.append(tile.name)
	assert_eq(shown, PackedStringArray(["DrillTile"]), "searches descriptions too")


func test_picking_a_tile_selects_the_tool_and_closes() -> void:
	var catalog: BuildCatalog = BUILD_CATALOG.instantiate()
	add_child_autofree(catalog)
	catalog.open()
	watch_signals(catalog)
	(catalog.tiles.get_node("GeneratorTile") as Button).pressed.emit()
	assert_signal_emitted_with_parameters(catalog, "tool_selected", [BuildingCatalog.GENERATOR])
	assert_false(catalog.visible)


func test_locked_tiles_are_disabled() -> void:
	var catalog: BuildCatalog = BUILD_CATALOG.instantiate()
	add_child_autofree(catalog)
	catalog.set_tool_locked(BuildingCatalog.MORTAR, true)
	var tile: Button = catalog.tiles.get_node("ChargeTile") as Button
	assert_true(tile.disabled)
	assert_string_contains(tile.tooltip_text, "Locked")
