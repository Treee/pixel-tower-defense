extends ScenarioTest
## The real pace of progression, to compare with ProgressionSim (issue #56): the bot plays runs on
## the surface as a new player would (turrets locked, no tech), its lifetime progress carried from
## run to run, buying the cheapest tech level as soon as it can, as the simulator does. One line a
## game minute, one per milestone and purchase, one "PACE RUN" line per run; it judges nothing.
## Times are game time, so at 1x speed. One test per seed, so they can be started one by one:
##   .\test\scenarios\run_scenarios.ps1 -Bench -Select bench_pace -Test seed_a

const RUNS: int = 2
const RUN_MINUTES: float = 30.0
const SPEED: float = 3.0

var _label: String = ""
var _lifetime: LifetimeProgress
## Game seconds of the runs before this one.
var _time_before: float = 0.0
## Enemies the flow and its surges sent this run (dens left out).
var _sent: int = 0


func test_seed_a() -> void:
	await _campaign(4242)


func test_seed_b() -> void:
	await _campaign(9218256)


func test_seed_c() -> void:
	await _campaign(1717)


func _campaign(map_seed: int) -> void:
	# Its own file: buying tech saves at once, and must never reach the player's progress.
	var path: String = "user://bench_pace_%d.cfg" % map_seed
	_remove_saves(path)
	_lifetime = autofree(LifetimeProgress.new())
	_lifetime.load_from(path)
	_lifetime.milestone_reached.connect(func(milestone: MilestoneCatalog.Milestone) -> void:
		_note("MILESTONE %s%s" % [ProgressionSim.short_number(milestone.worth),
			" frees %s" % BuildingCatalog.NAMES[milestone.turret] if milestone.turret >= 0 else ""]))
	_time_before = 0.0
	for number: int in range(1, RUNS + 1):
		_label = "%d run %d" % [map_seed, number]
		await _run()
	_remove_saves(path)
	pass_test("numbers only")


func _run() -> void:
	arena = 0
	core_pickup = true
	keep_locks = true
	await start_game(false, true, func(game: Main) -> void: game.lifetime = _lifetime, -1.0,
		int(_label.get_slice(" ", 0)), int(_label.get_slice(" ", 0)))
	Engine.max_fps = 0 # As fast as it goes: --fixed-fps keeps the game time right.
	_sent = 0
	waves.spawn_requested.connect(func(counts: Array[int]) -> void:
		for count: int in counts:
			_sent += count)
	var worth_before: float = _lifetime.worth
	var earned_before: int = _lifetime.points_earned()
	main.bot_player.set_active(true)
	main.set_time(false, SPEED)
	game_time = 0.0
	var next_line: float = 60.0
	while game_time < RUN_MINUTES * 60.0 and run_state.core_hp > 0:
		await next_frame()
		if game_time < next_line:
			continue
		next_line += 60.0
		_buy_cheapest()
		_note("L%d core %d | %d sent, %d kills, worth %d | %d turrets, base dps %d" % [waves.wave, run_state.core_hp,
			_sent, kills, roundi(_lifetime.worth - worth_before), main._built_turrets(), roundi(buildings.total_dps())])
	var hours: float = maxf(game_time, 1.0) / 3600.0
	_note("PACE RUN: %s at L%d after %.1f min, core %d | %d kills, %d an hour | worth %d | points earned %d, left %d | tech %s | counted %s" % [
		"FELL" if run_state.core_hp <= 0 else "stands", waves.wave, game_time / 60.0, run_state.core_hp, kills,
		roundi(kills / hours), roundi(_lifetime.worth - worth_before), _lifetime.points_earned() - earned_before,
		_lifetime.points(), _levels(), main.counts_for_lifetime()])
	_time_before += game_time
	main.queue_free()
	main = null
	await get_tree().process_frame
	await get_tree().process_frame
	MapSetup.clear()
	Engine.time_scale = 1.0


# Always the cheapest next level, as ProgressionSim.spend.
func _buy_cheapest() -> void:
	while true:
		var pick: int = -1
		for track: TechCatalog.Track in TechCatalog.Track.values():
			if _lifetime.can_buy_tech(track) and (pick < 0 or _price(track) < _price(pick)):
				pick = track
		if pick < 0 or not actions.buy_tech(pick as TechCatalog.Track):
			return
		_note("BOUGHT %s %d" % [TechCatalog.NAMES[pick], _lifetime.tech_level(pick as TechCatalog.Track)])


func _price(track: int) -> int:
	return TechCatalog.cost(track as TechCatalog.Track, _lifetime.tech_level(track as TechCatalog.Track))


func _levels() -> String:
	var parts: PackedStringArray = []
	for track: TechCatalog.Track in TechCatalog.Track.values():
		parts.append("%s %d" % [TechCatalog.NAMES[track], _lifetime.tech_level(track)])
	return ", ".join(parts)


func _note(text: String) -> void:
	print("[%s %5.1f min, %5.1f in all] %s" % [_label, game_time / 60.0, (_time_before + game_time) / 60.0, text])


func _remove_saves(path: String) -> void:
	for file: String in [path, path + LifetimeProgress.BACKUP]:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(file)
