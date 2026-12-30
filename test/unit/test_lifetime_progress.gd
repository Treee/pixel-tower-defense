extends GutTest
## LifetimeProgress: kills, their worth and the multipliers kept apart, and a save that survives
## damage. Uses its own file, never the player's.

const TEST_PATH: String = "user://test_lifetime.cfg"
const DAMAGED_TEXT: String = "[totals\nkills=="

var progress: LifetimeProgress


func before_each() -> void:
	_remove_files()
	progress = _open()


func after_all() -> void:
	_remove_files()


func test_a_kill_adds_one_whatever_the_multipliers() -> void:
	progress.set_multiplier(&"tree", 1.5)
	progress.set_multiplier(&"tier", 4.0)
	progress.add_kills(10)
	assert_eq(progress.kills, 10)
	assert_eq(progress.worth, 60.0)


func test_a_new_multiplier_only_counts_for_later_kills() -> void:
	progress.add_kills(10)
	progress.set_multiplier(&"tree", 2.0)
	assert_eq(progress.worth, 10.0, "earlier kills keep their worth")
	progress.add_kills(10)
	assert_eq(progress.worth, 30.0)
	assert_eq(progress.kills, 20)


func test_multipliers_are_read_by_source_and_together() -> void:
	assert_eq(progress.total_multiplier(), 1.0)
	progress.set_multiplier(&"tree", 1.5)
	progress.set_multiplier(&"tier", 2.0)
	assert_eq(progress.multiplier(&"tree"), 1.5)
	assert_eq(progress.multiplier(&"tier"), 2.0)
	assert_eq(progress.multiplier(&"unknown"), 1.0)
	assert_eq(progress.total_multiplier(), 3.0)
	assert_eq(progress.multipliers().size(), 2)


func test_nothing_counts_while_not_recording() -> void:
	progress.recording = false
	progress.add_kills(10)
	progress.save_if_changed()
	assert_eq(progress.kills, 0)
	assert_eq(progress.worth, 0.0)
	assert_false(FileAccess.file_exists(TEST_PATH), "nothing to save")


func test_totals_survive_a_restart() -> void:
	progress.set_multiplier(&"tree", 1.1)
	progress.add_kills(987_654_321)
	progress.save_if_changed()
	var loaded: LifetimeProgress = _open()
	assert_eq(loaded.kills, 987_654_321)
	assert_almost_eq(loaded.worth, progress.worth, 0.001)
	assert_eq(loaded.multipliers().size(), 0, "multipliers belong to whoever sets them")


func test_a_damaged_save_falls_back_to_the_backup() -> void:
	progress.add_kills(5)
	progress.save()
	progress.add_kills(5)
	progress.save()
	_damage(TEST_PATH)
	var loaded: LifetimeProgress = _open()
	assert_engine_error("parse error")
	assert_push_warning("is damaged")
	assert_eq(loaded.kills, 5, "the save before the last")
	assert_true(FileAccess.file_exists(TEST_PATH + LifetimeProgress.DAMAGED), "the damaged file is kept")
	loaded.add_kills(1)
	loaded.save()
	assert_eq(_open().kills, 6, "saving works again")


func test_a_missing_save_falls_back_to_the_backup() -> void:
	progress.add_kills(5)
	progress.save()
	DirAccess.rename_absolute(TEST_PATH, TEST_PATH + LifetimeProgress.BACKUP)
	assert_eq(_open().kills, 5)


func test_impossible_values_count_as_damaged() -> void:
	var file: ConfigFile = ConfigFile.new()
	file.set_value("totals", "kills", -3)
	file.set_value("totals", "worth", "lots")
	file.save(TEST_PATH)
	assert_eq(_open().kills, 0)
	assert_push_warning("is damaged")


func test_saving_keeps_sections_it_does_not_know() -> void:
	progress.add_kills(1)
	progress.save()
	var file: ConfigFile = ConfigFile.new()
	file.load(TEST_PATH)
	file.set_value("future", "something", true)
	file.save(TEST_PATH)
	_open().save()
	file.clear()
	file.load(TEST_PATH)
	assert_true(file.get_value("future", "something", false))


func test_a_reset_starts_from_zero_and_keeps_the_old_save() -> void:
	progress.add_kills(2_000_000)
	assert_true(progress.buy_tech(TechCatalog.Track.WORTH))
	watch_signals(progress)
	assert_true(progress.reset())
	assert_eq(progress.kills, 0)
	assert_eq(progress.worth, 0.0)
	assert_eq(progress.points(), 0)
	assert_eq(progress.tech_level(TechCatalog.Track.WORTH), 0)
	assert_eq(progress.total_multiplier(), 1.0, "the Worth track's multiplier is gone too")
	assert_signal_emitted(progress, "totals_changed")
	assert_eq(_open().kills, 0, "still zero after a restart")
	var old: LifetimeProgress = autofree(LifetimeProgress.new())
	old.load_from(TEST_PATH + LifetimeProgress.BEFORE_RESET)
	assert_eq(old.kills, 2_000_000, "the old progress is kept as a file")
	assert_eq(old.tech_level(TechCatalog.Track.WORTH), 1)


func test_the_settings_ask_before_a_reset() -> void:
	var window: SettingsWindow = (load("res://game/ui/settings_window.tscn") as PackedScene).instantiate()
	add_child_autofree(window)
	watch_signals(window)
	window.toggle()
	window.reset_button.pressed.emit()
	assert_true(window.reset_dialog.visible, "the button only asks")
	assert_true(window.reset_dialog.get_cancel_button().has_focus(), "Enter cancels")
	assert_signal_not_emitted(window, "progress_reset_confirmed")
	window.reset_dialog.confirmed.emit()
	assert_signal_emitted(window, "progress_reset_confirmed")


func _open() -> LifetimeProgress:
	var opened: LifetimeProgress = autofree(LifetimeProgress.new())
	opened.load_from(TEST_PATH)
	return opened


func _damage(path: String) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(DAMAGED_TEXT)
	file.close()


func _remove_files() -> void:
	for base: String in [TEST_PATH, TEST_PATH + LifetimeProgress.BACKUP, TEST_PATH + LifetimeProgress.BEFORE_RESET]:
		for path: String in [base, base + LifetimeProgress.DAMAGED, base + ".tmp"]:
			if FileAccess.file_exists(path):
				DirAccess.remove_absolute(path)


# --- Tech points and the tree -------------------------------------------------------------

func test_kills_and_milestones_earn_points_by_worth() -> void:
	progress.set_multiplier(&"test", 2.0)
	progress.add_kills(400)
	assert_eq(progress.points(), 800, "by worth, not kills")
	progress.add_kills(100)
	assert_eq(progress.points(), 1_000 + MilestoneCatalog.points_at(1_000.0), "and the milestone's")


func test_spending_points_lowers_no_total() -> void:
	progress.add_kills(20_000)
	var kills_before: int = progress.kills
	var worth_before: float = progress.worth
	var points_before: int = progress.points()
	var price: int = TechCatalog.cost(TechCatalog.Track.DAMAGE, 0)
	assert_true(progress.buy_tech(TechCatalog.Track.DAMAGE))
	assert_eq(progress.points(), points_before - price)
	assert_eq(progress.kills, kills_before)
	assert_eq(progress.worth, worth_before)


func test_a_level_needs_its_points_and_a_track_ends() -> void:
	watch_signals(progress)
	assert_false(progress.buy_tech(TechCatalog.Track.DAMAGE), "no points")
	assert_signal_not_emitted(progress, "tech_changed")
	progress.add_kills(10_000_000)
	for level: int in TechCatalog.max_level():
		assert_true(progress.buy_tech(TechCatalog.Track.DAMAGE), "level %d" % (level + 1))
	assert_false(progress.buy_tech(TechCatalog.Track.DAMAGE), "maxed")
	assert_eq(progress.tech_level(TechCatalog.Track.DAMAGE), TechCatalog.max_level())
	assert_eq(progress.tech_level(TechCatalog.Track.ECONOMY), 0)


func test_the_worth_track_counts_for_later_kills_at_once() -> void:
	progress.add_kills(1_000_000)
	var before: float = progress.worth
	assert_true(progress.buy_tech(TechCatalog.Track.WORTH))
	assert_eq(progress.worth, before, "earlier kills keep their worth")
	progress.add_kills(100)
	assert_almost_eq(progress.worth - before, 100.0 * TechCatalog.scale(TechCatalog.Track.WORTH, 1), 0.01)
	assert_eq(progress.kills, 1_000_100)


func test_levels_survive_a_restart() -> void:
	progress.add_kills(1_000_000)
	progress.buy_tech(TechCatalog.Track.WORTH)
	progress.buy_tech(TechCatalog.Track.DAMAGE)
	var loaded: LifetimeProgress = _open()
	assert_eq(loaded.tech_level(TechCatalog.Track.WORTH), 1, "saved when bought")
	assert_eq(loaded.tech_level(TechCatalog.Track.DAMAGE), 1)
	assert_eq(loaded.points(), progress.points())
	assert_eq(loaded.total_multiplier(), progress.total_multiplier(), "the Worth track works again")


func test_impossible_levels_count_as_damaged() -> void:
	progress.add_kills(5)
	progress.save()
	var file: ConfigFile = ConfigFile.new()
	file.load(TEST_PATH)
	file.set_value("tech", "damage", -1)
	file.save(TEST_PATH)
	assert_eq(_open().kills, 0)
	assert_push_warning("is damaged")
