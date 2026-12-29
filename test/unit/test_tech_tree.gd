extends GutTest
## The tech tree's tracks (TechCatalog), what they do to a run's income, damage and start, and its
## window. Points and saving: test_lifetime_progress.gd.

const WINDOW: PackedScene = preload("res://game/ui/tech_window.tscn")
const TRACKER: PackedScene = preload("res://game/ui/hud/milestone_tracker.tscn")
const TEST_PATH: String = "user://test_tech_window.cfg"


func after_all() -> void:
	for path: String in [TEST_PATH, TEST_PATH + LifetimeProgress.BACKUP]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


func test_every_track_has_its_texts_and_rising_prices() -> void:
	assert_eq(TechCatalog.Track.size(), TechCatalog.count())
	assert_eq(TechCatalog.KEYS.size(), TechCatalog.count())
	assert_eq(TechCatalog.DESCRIPTIONS.size(), TechCatalog.count())
	assert_gt(TechCatalog.max_level(), 0)
	for track: TechCatalog.Track in TechCatalog.Track.values():
		assert_gt(TechCatalog.cost(track, 1), TechCatalog.cost(track, 0), TechCatalog.NAMES[track])
		assert_eq(TechCatalog.total_cost(track, 0), 0)
		assert_eq(TechCatalog.total_cost(track, 2), TechCatalog.cost(track, 0) + TechCatalog.cost(track, 1))
		assert_eq(TechCatalog.scale(track, 0), 1.0, "level 0 changes nothing")
		assert_ne(TechCatalog.effect_text(track, 0), TechCatalog.effect_text(track, 1))


func test_a_charge_grows_its_area_as_much_as_others_grow_damage() -> void:
	var damage: float = TechCatalog.turret_damage(BuildingCatalog.GUN, 1)
	var radius: float = TechCatalog.turret_damage(BuildingCatalog.MORTAR, 1)
	assert_gt(damage, 1.0)
	assert_almost_eq(radius * radius, damage, 0.0001)


func test_damage_tech_and_upgrades_multiply() -> void:
	var buildings: Buildings = autofree(Buildings.new())
	var track: int = UpgradeCatalog.combat_track(BuildingCatalog.GUN, UpgradeCatalog.Stat.DAMAGE)
	buildings.tech_damage_level = 1
	var tech: float = TechCatalog.scale(TechCatalog.Track.DAMAGE, 1)
	assert_almost_eq(buildings.combat_scales(BuildingCatalog.GUN).x, tech, 0.0001)
	buildings.apply_upgrade(track, 1)
	buildings.apply_upgrade(track, 2)
	assert_almost_eq(buildings.combat_scales(BuildingCatalog.GUN).x, tech * UpgradeCatalog.scale(track, 2), 0.0001,
		"the tech tree's part counts once, however often an upgrade is bought")


func test_income_tech_adds_its_share_of_pickups_and_nothing_else() -> void:
	var state: RunState = autofree(RunState.new())
	state.reset()
	var start: int = state.amount_of(ResourceCatalog.RUBBLE)
	state.income_scale = 1.15
	for i: int in 100:
		state.earn(ResourceCatalog.RUBBLE, 1, "Core pickup")
	assert_almost_eq(state.amount_of(ResourceCatalog.RUBBLE) - start, 115, 1, "small pickups add up")
	var before: int = state.amount_of(ResourceCatalog.RUBBLE)
	state.add(ResourceCatalog.RUBBLE, 100, "Selling")
	assert_eq(state.amount_of(ResourceCatalog.RUBBLE), before + 100, "refunds aren't income")


func test_a_head_start_may_pass_the_cap() -> void:
	var state: RunState = autofree(RunState.new())
	state.reset()
	var cap: int = state.capacity_of(ResourceCatalog.RUBBLE)
	state.grant_head_start(ResourceCatalog.RUBBLE, cap)
	var held: int = state.amount_of(ResourceCatalog.RUBBLE)
	assert_gt(held, cap)
	assert_eq(state.add(ResourceCatalog.RUBBLE, 10), 0, "but nothing more comes in")
	assert_eq(state.amount_of(ResourceCatalog.RUBBLE), held)


func test_a_run_can_skip_waves() -> void:
	var waves: WaveDirector = autofree(WaveDirector.new())
	watch_signals(waves)
	waves.start(1, 5)
	assert_eq(waves.wave, 5)
	assert_eq((get_signal_parameters(waves, "forecast_changed")[0] as WavePlan).wave, 6)
	waves.skip_break()
	assert_eq(waves.wave, 6)


func test_the_window_shows_and_sells_levels() -> void:
	var lifetime: LifetimeProgress = autofree(LifetimeProgress.new())
	lifetime.load_from(TEST_PATH)
	var window: TechWindow = WINDOW.instantiate()
	add_child_autofree(window)
	window.toggle()
	assert_false(window.visible, "nothing to show without progress")
	window.setup(lifetime)
	window.buy_pressed.connect(lifetime.buy_tech)
	window.toggle()
	assert_true(window.visible)
	var row: TechRow = window.track_rows.get_child(TechCatalog.Track.DAMAGE) as TechRow
	assert_true(row.buy_button.disabled, "no points yet")
	lifetime.add_kills(TechCatalog.cost(TechCatalog.Track.DAMAGE, 0))
	assert_false(row.buy_button.disabled, "it follows the points while open")
	row.buy_button.pressed.emit()
	assert_eq(lifetime.tech_level(TechCatalog.Track.DAMAGE), 1)
	assert_string_starts_with(row.level_label.text, "1/")
	assert_true(row.buy_button.disabled, "the next one costs more")


func test_the_tracker_shows_points_and_opens_the_tree() -> void:
	var tracker: MilestoneTracker = TRACKER.instantiate()
	add_child_autofree(tracker)
	watch_signals(tracker)
	tracker.show_tech(16_500, 1)
	assert_string_contains(tracker.tech_button.text, "16.5k")
	assert_string_contains(tracker.tech_button.tooltip_text, "1 can be bought")
	tracker.tech_button.pressed.emit()
	assert_signal_emitted(tracker, "tech_pressed")
