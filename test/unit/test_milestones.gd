extends GutTest
## The milestone ladder (MilestoneCatalog), what reaching one gives, and how the HUD tells it.

const TRACKER: PackedScene = preload("res://game/ui/hud/milestone_tracker.tscn")
const POPUP: PackedScene = preload("res://game/ui/hud/milestone_popup.tscn")


func test_ladder_is_ten_a_decade_then_ten_blocks() -> void:
	var ladder: Array[MilestoneCatalog.Milestone] = MilestoneCatalog.ladder()
	assert_eq(ladder.size(), 60, "50 from 1k to 80M, 100M, then 200M..1B")
	assert_eq(ladder[0].worth, 1e3)
	assert_eq(ladder[0].rarity, MilestoneCatalog.Rarity.RARE)
	assert_eq(ladder[1].worth, 1.2e3)
	assert_eq(ladder[1].rarity, MilestoneCatalog.Rarity.COMMON)
	assert_eq(ladder[3].rarity, MilestoneCatalog.Rarity.UNCOMMON, "2k")
	assert_eq(ladder[7].rarity, MilestoneCatalog.Rarity.UNCOMMON, "5k")
	var epics: Array[float] = []
	for milestone: MilestoneCatalog.Milestone in ladder:
		if milestone.rarity == MilestoneCatalog.Rarity.EPIC:
			epics.append(milestone.worth)
	assert_eq(epics, [1e6, 1e7, 1e8] as Array[float])
	assert_eq(ladder[-1].worth, 1e9)
	assert_eq(ladder[-1].rarity, MilestoneCatalog.Rarity.LEGENDARY)
	for index: int in range(1, ladder.size()):
		assert_gt(ladder[index].worth, ladder[index - 1].worth, "rising at %d" % index)


func test_every_milestone_gives_a_turret_or_points() -> void:
	var turrets: Array[int] = []
	for milestone: MilestoneCatalog.Milestone in MilestoneCatalog.ladder():
		if milestone.turret >= 0:
			turrets.append(milestone.turret)
			assert_eq(milestone.points, 0)
		else:
			assert_gt(milestone.points, 0, "at %d" % milestone.worth)
	assert_eq(turrets, [BuildingCatalog.RAIL, BuildingCatalog.MORTAR, BuildingCatalog.PULSE,
		BuildingCatalog.FLAME] as Array[int], "every turret but the Riveter, each once")


func test_rewards_follow_from_the_worth() -> void:
	assert_eq(MilestoneCatalog.turrets_at(1_999.0), [] as Array[int])
	assert_eq(MilestoneCatalog.turrets_at(2_000.0), [BuildingCatalog.RAIL] as Array[int])
	assert_eq(MilestoneCatalog.turrets_at(1e9).size(), 4)
	assert_eq(MilestoneCatalog.points_at(999.0), 0)
	var first: int = MilestoneCatalog.ladder()[0].points
	assert_eq(MilestoneCatalog.points_at(1_000.0), first)
	assert_eq(MilestoneCatalog.points_at(2_000.0), MilestoneCatalog.points_at(1_999.0), "a turret, no points")


func test_next_and_progress() -> void:
	assert_eq(MilestoneCatalog.next_after(0.0).worth, 1e3)
	assert_eq(MilestoneCatalog.next_after(1e3).worth, 1.2e3, "one that is reached isn't next")
	assert_null(MilestoneCatalog.next_after(1e9))
	assert_almost_eq(MilestoneCatalog.progress(500.0), 0.5, 0.001)
	assert_almost_eq(MilestoneCatalog.progress(1_100.0), 0.5, 0.001, "from the last one, not from 0")
	assert_eq(MilestoneCatalog.progress(2e9), 1.0)


func test_each_milestone_is_announced_once() -> void:
	var progress: LifetimeProgress = autofree(LifetimeProgress.new())
	var reached: Array[float] = []
	progress.milestone_reached.connect(func(milestone: MilestoneCatalog.Milestone) -> void:
		reached.append(milestone.worth))
	progress.add_kills(999)
	assert_eq(reached, [] as Array[float])
	progress.add_kills(1)
	progress.add_kills(1)
	assert_eq(reached, [1e3] as Array[float])
	progress.set_multiplier(&"tree", 10.0)
	progress.add_kills(50)
	assert_eq(reached, [1e3, 1.2e3, 1.5e3] as Array[float], "by worth, and none skipped")


func test_a_free_turret_is_unlocked_once() -> void:
	var state: RunState = autofree(RunState.new())
	state.reset()
	watch_signals(state)
	assert_true(state.unlock(BuildingCatalog.RAIL))
	assert_true(state.is_unlocked(BuildingCatalog.RAIL))
	assert_false(state.is_unlocked(BuildingCatalog.MORTAR))
	assert_false(state.unlock(BuildingCatalog.RAIL), "already open")
	assert_false(state.unlock(BuildingCatalog.GUN), "never locked")
	assert_signal_emit_count(state, "upgrade_changed", 1)
	assert_eq(state.amount_of(ResourceCatalog.ORE), 0, "free")


func test_the_tracker_shows_kills_and_the_next_milestone() -> void:
	var tracker: MilestoneTracker = TRACKER.instantiate()
	add_child_autofree(tracker)
	assert_false(tracker.visible, "nothing to show yet")
	tracker.show_totals(1_234, 1_960.0, 1.5, true)
	assert_true(tracker.visible)
	assert_eq(tracker.kills_label.text, "1,234", "real kills, not worth")
	assert_eq(tracker.next_label.text, "1.9k / 2k", "rounded down: not there yet")
	assert_string_contains(tracker.tooltip_text, "Drill")
	tracker.show_totals(1_234, 1_960.0, 1.5, false)
	assert_string_contains(tracker.tooltip_text, "doesn't count")
	tracker.show_totals(1, 1e9, 1.0, true)
	assert_eq(tracker.next_label.text, "All reached")


func test_popups_wait_for_each_other_and_ignore_the_mouse() -> void:
	var popup: MilestonePopup = POPUP.instantiate()
	popup.fade_in_seconds = 0.01
	popup.hold_seconds = 0.05
	popup.hold_seconds_waiting = 0.05
	popup.fade_out_seconds = 0.01
	add_child_autofree(popup)
	assert_eq(popup.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	for part: Node in popup.find_children("*", "Control", true, false):
		assert_eq((part as Control).mouse_filter, Control.MOUSE_FILTER_IGNORE, part.name)
	var ladder: Array[MilestoneCatalog.Milestone] = MilestoneCatalog.ladder()
	popup.show_milestone(ladder[2])
	popup.show_milestone(ladder[3])
	assert_true(popup.visible)
	assert_string_contains(popup.reward_label.text, "tech points")
	await wait_until(func() -> bool: return popup.reward_label.text.contains("Drill"), 2.0)
	assert_string_contains(popup.reward_label.text, "Drill unlocked")
	await wait_until(func() -> bool: return not popup.visible, 2.0)
	assert_false(popup.visible, "gone by itself")


func test_numbers_for_the_hud() -> void:
	assert_eq(UiContent.grouped_number(0), "0")
	assert_eq(UiContent.grouped_number(999), "999")
	assert_eq(UiContent.grouped_number(1_234_567), "1,234,567")
	assert_eq(UiContent.short_number(999.9), "999")
	assert_eq(UiContent.short_number(1_200.0), "1.2k")
	assert_eq(UiContent.short_number(999_999.0), "999.9k")
	assert_eq(UiContent.short_number(1e9), "1B")
	for milestone: MilestoneCatalog.Milestone in MilestoneCatalog.ladder():
		assert_almost_eq(_long(UiContent.short_number(milestone.worth)), milestone.worth, 1.0, "exact in short")


func _long(text: String) -> float:
	return text.to_float() * float({"k": 1e3, "M": 1e6, "B": 1e9}[text.right(1)])
