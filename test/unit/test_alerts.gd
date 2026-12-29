extends GutTest
## Phase 4 of the UI: the wave carousel's tile states, the alert board, the exception markers'
## clustering and edge arrows, and the building problems they are fed from.

const AT: Vector2 = Vector2(76, 64)

var _state: RunState
var _buildings: Buildings


func before_each() -> void:
	_state = autofree(RunState.new())
	_state.reset()
	_buildings = autofree(Buildings.new())
	_buildings.setup(_state, Vector2(64, 64), 4.0)


func _built_gun(at: Vector2 = AT) -> int:
	var slot: int = _buildings.buy(at, BuildingCatalog.GUN)
	_buildings.debug_complete(slot)
	return slot


# --- Wave carousel ---

func test_tile_states_around_the_current_wave() -> void:
	assert_eq(WaveCarousel.state_of(0, 5, true), WaveTile.State.EMPTY)
	assert_eq(WaveCarousel.state_of(4, 5, true), WaveTile.State.DONE)
	assert_eq(WaveCarousel.state_of(5, 5, true), WaveTile.State.ACTIVE)
	assert_eq(WaveCarousel.state_of(6, 5, true), WaveTile.State.NEXT, "next after the one being fought")
	assert_eq(WaveCarousel.state_of(7, 5, true), WaveTile.State.PROVISIONAL)
	assert_eq(WaveCarousel.state_of(5 + WaveCarousel.LOOKAHEAD + 1, 5, true), WaveTile.State.UNKNOWN)


func test_in_a_break_the_coming_wave_is_next() -> void:
	assert_eq(WaveCarousel.state_of(5, 5, false), WaveTile.State.NEXT)
	assert_eq(WaveCarousel.state_of(6, 5, false), WaveTile.State.PROVISIONAL)


func test_tiles_before_the_focus() -> void:
	assert_eq(WaveCarousel.tiles_before(5), 2)
	assert_eq(WaveCarousel.tiles_before(3), 1)
	assert_eq(WaveCarousel.tiles_before(2), 0, "two tiles: the current and the next")


func test_the_boss_is_shown_first_then_by_count() -> void:
	var few: EnemyVariant = EnemyVariant.new(EnemyCatalog.SWARM, 3)
	var many: EnemyVariant = EnemyVariant.new(EnemyCatalog.MULTIPIXEL, 30)
	var boss: EnemyVariant = EnemyVariant.new(EnemyCatalog.MULTIPIXEL, 1)
	boss.affixes = EnemyVariant.BOSS
	var order: Array[EnemyVariant] = WaveTile.shown_order([few, many, boss])
	assert_eq(order, [boss, many, few] as Array[EnemyVariant])


func test_a_wave_record_keeps_its_plan() -> void:
	var wave_log: WaveLog = WaveLog.new()
	var plan: WavePlan = WavePlan.new(3, [5, 0, 0, 0] as Array[int])
	wave_log.begin(plan)
	assert_eq(wave_log.record_of(3).plan, plan)
	assert_null(wave_log.record_of(2))


# --- Alert board ---

func test_problems_group_by_kind() -> void:
	var board: AlertBoard = AlertBoard.new()
	board.set_problems([
		{"slot": 1, "kind": BuildingCatalog.GUN, "at": Vector2(1, 1), "problem": Buildings.Problem.NO_AMMO},
		{"slot": 2, "kind": BuildingCatalog.GUN, "at": Vector2(2, 2), "problem": Buildings.Problem.NO_AMMO},
		{"slot": 3, "kind": BuildingCatalog.GUN, "at": Vector2(3, 3), "problem": Buildings.Problem.RUIN},
	] as Array[Dictionary])
	var alerts: Array[AlertBoard.Alert] = board.alerts(0)
	assert_eq(alerts.size(), 2)
	assert_eq(alerts[0].symbol, &"ruin", "most urgent first")
	assert_eq(alerts[1].count, 2)
	assert_eq(alerts[1].entries[1]["at"], Vector2(2, 2), "each entry can be located")
	board.set_problems([] as Array[Dictionary])
	assert_eq(board.alerts(0).size(), 0, "gone once nothing has the problem")


func test_events_merge_by_id_and_expire() -> void:
	var board: AlertBoard = AlertBoard.new()
	board.raise(&"core", &"alert", BuildingInfo.Severity.DANGER, "Core under attack", "90", Vector2.ZERO, 0, 8.0, true)
	board.raise(&"core", &"alert", BuildingInfo.Severity.DANGER, "Core under attack", "80", Vector2.ZERO, 1000, 8.0, true)
	var alerts: Array[AlertBoard.Alert] = board.alerts(1000)
	assert_eq(alerts.size(), 1, "a repeat extends the alert")
	assert_eq(alerts[0].count, 2)
	assert_eq(alerts[0].entries[0]["text"], "80", "newest first")
	assert_eq(board.alerts(8999).size(), 1, "lasts from the latest hit")
	assert_eq(board.alerts(9000).size(), 0)


func test_events_come_before_problems() -> void:
	var board: AlertBoard = AlertBoard.new()
	board.set_problems([{"slot": 1, "kind": BuildingCatalog.GUN, "at": Vector2.ZERO, "problem": Buildings.Problem.RUIN}] as Array[Dictionary])
	board.raise(&"den", &"den", BuildingInfo.Severity.DANGER, "Den woke", "north", null, 0, 30.0)
	var alerts: Array[AlertBoard.Alert] = board.alerts(0)
	assert_eq(alerts[0].id, &"den")
	assert_false(alerts[0].entries[0].has("at"), "no position given")


# --- Exception markers ---

func test_close_markers_merge_with_the_most_urgent_problem() -> void:
	var points: PackedVector2Array = PackedVector2Array([Vector2(1, 1), Vector2(5, 5), Vector2(100, 100)])
	var kinds: PackedInt32Array = PackedInt32Array([Buildings.Problem.NO_AMMO, Buildings.Problem.RUIN, Buildings.Problem.DARK])
	var merged: Array[Dictionary] = ExceptionOverlay.clusters(points, kinds, 22.0)
	assert_eq(merged.size(), 2)
	assert_eq(merged[0]["count"], 2)
	assert_eq(merged[0]["problem"], Buildings.Problem.RUIN)
	assert_eq(merged[1]["count"], 1)


func test_edge_arrows_sit_inside_the_screen_toward_the_target() -> void:
	var screen: Rect2 = Rect2(0, 0, 200, 100)
	assert_eq(ExceptionOverlay.edge_point(screen, Vector2(50, 50), 10.0), Vector2(50, 50), "on screen: itself")
	assert_eq(ExceptionOverlay.edge_point(screen, Vector2(1000, 50), 10.0), Vector2(190, 50), "straight right")
	assert_eq(ExceptionOverlay.edge_point(screen, Vector2(100, -500), 10.0), Vector2(100, 10), "straight up")


# --- Building problems ---

func test_a_healthy_built_gun_has_no_problem() -> void:
	var slot: int = _built_gun()
	_buildings._ammo[slot] = 10.0
	assert_eq(_buildings.problem_of(slot), -1)
	assert_eq(_buildings.problems().size(), 0)


func test_an_empty_gun_is_reported_only_after_a_grace() -> void:
	var slot: int = _built_gun()
	_buildings._ammo[slot] = 0.0
	_state.spend(_state.amount_of(ResourceCatalog.POWER), ResourceCatalog.POWER)
	_buildings.core_power_rate = 0.0 # Nothing to refill with.
	_buildings._process(0.1)
	assert_eq(_buildings.problem_of(slot), -1, "it may refill in a moment")
	_buildings._clock += Buildings.AMMO_ALERT_SECONDS
	assert_eq(_buildings.problem_of(slot), Buildings.Problem.NO_AMMO)
	var levels: PackedVector4Array = PackedVector4Array()
	levels.resize(slot + 1)
	levels[slot] = Vector4(10.0, 0.0, 0.0, 0.0)
	_buildings.set_ammo_levels(levels)
	_buildings._process(0.1)
	assert_eq(_buildings.problem_of(slot), -1, "not once it holds shots again")


func test_a_building_out_of_every_transmitters_reach_is_no_trouble() -> void:
	var slot: int = _buildings.buy(Vector2(64, 64) + Vector2(200, 0), BuildingCatalog.GUN)
	assert_eq(_buildings.problem_of(slot), -1)
	assert_eq(_buildings.problems().size(), 0)


func test_every_problem_has_a_name_picture_and_urgency() -> void:
	for problem: int in Buildings.Problem.values():
		assert_lt(problem, Buildings.PROBLEM_NAMES.size())
		assert_true(AlertBoard.PROBLEM_SYMBOLS[problem] in UiIcons.SYMBOL_ROWS, "a picture for problem %d" % problem)
		assert_lt(problem, AlertBoard.PROBLEM_SEVERITY.size())


func test_an_unpaid_ruin_is_the_most_urgent() -> void:
	var slot: int = _built_gun()
	_state.spend(_state.amount_of(ResourceCatalog.RUBBLE), ResourceCatalog.RUBBLE, "Test")
	var levels: PackedVector4Array = PackedVector4Array()
	levels.resize(slot + 1)
	levels[slot] = Vector4(0.0, 0.0, 0.0, 999.0)
	_buildings.set_ammo_levels(levels)
	assert_eq(_buildings.problem_of(slot), Buildings.Problem.RUIN)
