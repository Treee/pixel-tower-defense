extends GutTest
## Phase 3 of the UI: the structured building snapshot (BuildingInfo) the inspector and
## tooltips are composed from, the selection summary, the inspector's words, and the build
## controller's placement reasons, narrowing and relocation.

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
	_buildings._deliver_power(slot, BuildingCatalog.COSTS[kind])
	return slot


func test_a_blueprint_reports_its_progress() -> void:
	var slot: int = _buildings.buy(AT, BuildingCatalog.GUN)
	var info: BuildingInfo = _buildings.info(slot)
	assert_eq(info.state, BuildingInfo.State.BLUEPRINT)
	assert_eq(info.build_cost, BuildingCatalog.COSTS[BuildingCatalog.GUN])
	assert_string_contains(info.status(), "Blueprint")
	assert_eq(InspectorText.meters(info)[0][0], "Build", "only the build meter while not built")


func test_a_built_turret_has_ammo_combat_and_levels() -> void:
	var info: BuildingInfo = _buildings.info(_built(BuildingCatalog.GUN))
	assert_true(info.is_built())
	assert_true(info.has_ammo and info.has_combat and info.has_level)
	assert_false(info.has_mode or info.is_relay or info.has_output)
	assert_almost_eq(info.dps, BuildingCatalog.BASE_DPS[BuildingCatalog.GUN], 0.001)
	assert_almost_eq(info.reach, BuildingCatalog.RANGES[BuildingCatalog.GUN], 0.001)
	assert_eq(info.status(), "Out of ammo", "a new gun holds no shots yet")
	assert_eq(info.severity(), BuildingInfo.Severity.DANGER)


func test_combat_upgrades_reach_the_snapshot() -> void:
	var slot: int = _built(BuildingCatalog.GUN)
	var track: int = UpgradeCatalog.combat_track(BuildingCatalog.GUN, UpgradeCatalog.Stat.DAMAGE)
	_buildings.apply_upgrade(track, 2)
	var scale: float = UpgradeCatalog.scale(track, 2)
	var info: BuildingInfo = _buildings.info(slot)
	assert_almost_eq(info.dps, BuildingCatalog.BASE_DPS[BuildingCatalog.GUN] * scale, 0.001)
	assert_almost_eq(info.damage_bonus, scale - 1.0, 0.001)
	assert_string_contains(InspectorText.stats(info)[0][1], "%")


func test_an_extractor_has_modes_and_stores() -> void:
	var slot: int = _built(BuildingCatalog.EXTRACTOR)
	_buildings.set_mode(slot, Buildings.ExtractorMode.CLEAR)
	var info: BuildingInfo = _buildings.info(slot)
	assert_true(info.has_mode)
	assert_eq(info.mode, Buildings.ExtractorMode.CLEAR)
	assert_eq(info.mode_names.size(), Buildings.ExtractorMode.size())
	assert_eq(info.description, Buildings.EXTRACTOR_MODE_DESCRIPTIONS[Buildings.ExtractorMode.CLEAR])
	assert_gt(info.store_cap, 0.0)


func test_a_transmitter_has_a_pickup_store_but_no_modes() -> void:
	var info: BuildingInfo = _buildings.info(_built(BuildingCatalog.TRANSMITTER))
	assert_true(info.has_store, "it picks up piles into a store")
	assert_false(info.has_mode)
	assert_gt(info.store_cap, 0.0)
	assert_eq(InspectorText.meters(info)[0][0], "Rubble", "the store shows as meters")


func test_the_core_is_a_relay_with_overdrive_and_queues() -> void:
	var gun: int = _buildings.buy(AT, BuildingCatalog.GUN)
	var info: BuildingInfo = _buildings.info(Network.CORE)
	assert_true(info.is_core and info.is_relay and info.has_overdrive)
	assert_eq(info.queue_counts.size(), 3)
	assert_eq(info.queue_counts[Buildings.Queue.BUILD], 1, "the blueprint waits for construction")
	assert_eq(info.connections.size(), 1)
	assert_eq(info.connections[0]["id"], gun)


func test_a_sold_building_has_no_snapshot() -> void:
	var slot: int = _built(BuildingCatalog.GUN)
	_buildings.sell(slot)
	assert_null(_buildings.info(slot))
	assert_eq(_buildings.infos([slot]).size(), 0)


func test_selection_summary_counts_kinds_and_trouble() -> void:
	var gun: int = _built(BuildingCatalog.GUN)
	var blueprint: int = _buildings.buy(AT + Vector2(10, 0), BuildingCatalog.GUN)
	var a: int = _built(BuildingCatalog.EXTRACTOR, AT + Vector2(0, 10))
	var b: int = _built(BuildingCatalog.EXTRACTOR, AT + Vector2(10, 10))
	var summary: SelectionSummary = SelectionSummary.of(_buildings.infos([gun, blueprint, a, b]))
	assert_eq(summary.total, 4)
	assert_eq(summary.kinds, {BuildingCatalog.GUN: 2, BuildingCatalog.EXTRACTOR: 2} as Dictionary[int, int])
	assert_eq(summary.blueprints, 1)
	assert_eq(summary.extractors(), 2)
	assert_eq(summary.shared_mode(), Buildings.ExtractorMode.GATHER)
	_buildings.set_mode(b, Buildings.ExtractorMode.EXTRACT)
	summary = SelectionSummary.of(_buildings.infos([a, b]))
	assert_eq(summary.shared_mode(), -1, "mixed modes")
	var problems: PackedStringArray = SelectionSummary.of(_buildings.infos([gun, blueprint])).problems()
	assert_true("1 blueprint" in problems)


func test_placement_text_shows_partial_affordability() -> void:
	var text: Array = InspectorText.placement({"kind": BuildingCatalog.GUN, "count": 5, "placeable": 3, "cost": 30,
		"budget": 35, "power": 30, "reasons": PackedStringArray(["Not enough rubble (5 more) (2)"])})
	assert_eq(text[0], "Riveter × 5")
	assert_string_contains(text[1][0], "Places 3 of 5: 30 rubble (you have 35)")
	assert_string_contains(text[1][1], "30 build power")
	assert_true("Not enough rubble (5 more) (2)" in text[1])
	assert_eq(text[2], BuildingInfo.Severity.WARNING)


func test_placement_inside_a_den_wake_radius_warns() -> void:
	var placing: Array = InspectorText.placement({"kind": BuildingCatalog.GUN, "count": 1, "placeable": 1, "cost": 10,
		"budget": 50, "power": 10, "reasons": PackedStringArray(), "wakes_den": true})
	assert_true(InspectorText.WAKES_DEN in placing[1])
	assert_eq(placing[2], BuildingInfo.Severity.WARNING)
	assert_eq(placing[3], 2, "cost and build power stay plain; only the warning is the status")
	var moving: Array = InspectorText.placement({"move": true, "count": 1, "kind": BuildingCatalog.GUN, "valid": true,
		"reasons": PackedStringArray(), "wakes_den": true})
	assert_true(InspectorText.WAKES_DEN in moving[1])
	assert_eq(moving[2], BuildingInfo.Severity.WARNING)
	var refused: Array = InspectorText.placement({"kind": BuildingCatalog.GUN, "count": 1, "placeable": 0, "cost": 0,
		"budget": 50, "price": 10, "power": 0, "reasons": PackedStringArray(["Rock in the way"]), "wakes_den": true})
	assert_false(InspectorText.WAKES_DEN in refused[1], "nothing would be built, so nothing wakes")


func test_den_circles_show_near_dens_and_mark_the_ones_a_ghost_wakes() -> void:
	var dens: Array[Vector2] = [Vector2(100, 100), Vector2(200, 100), Vector2(400, 400)]
	var cells: PackedVector2Array = PackedVector2Array([Vector2(130, 100), Vector2(250, 100)])
	var circles: Dictionary[Vector2, bool] = BuildController.den_circles(dens, cells, 40.0, 30.0)
	assert_eq(circles.size(), 2, "the far den shows no circle")
	assert_true(circles[Vector2(100, 100)], "30 px away: inside the wake radius")
	assert_false(circles[Vector2(200, 100)], "50 px away: near, but outside")
	assert_true(BuildController.den_circles(dens, cells, 0.0, 30.0).is_empty(), "no dens told yet")


func test_a_refused_spot_still_shows_the_price() -> void:
	var text: Array = InspectorText.placement({"kind": BuildingCatalog.GUN, "count": 1, "placeable": 0, "cost": 0,
		"budget": 239, "price": 10, "power": 0, "reasons": PackedStringArray(["Rock in the way"])})
	assert_eq(text[1], PackedStringArray(["10 rubble each (you have 239)", "Rock in the way"]))
	assert_eq(text[2], BuildingInfo.Severity.DANGER)


func test_move_text_is_free_or_explains_the_refusal() -> void:
	var ok: Array = InspectorText.placement({"move": true, "count": 3, "kind": BuildingCatalog.GUN, "valid": true,
		"reasons": PackedStringArray()})
	assert_eq(ok[0], "Move 3 riveters")
	assert_string_contains(ok[1][0], "Free")
	var refused: Array = InspectorText.placement({"move": true, "count": 1, "kind": -1, "valid": false,
		"reasons": PackedStringArray(["Rock in the way"])})
	assert_eq(refused[2], BuildingInfo.Severity.DANGER)
	assert_true("Rock in the way" in refused[1])


func test_controller_explains_refused_spots_and_narrows() -> void:
	var controller: BuildController = add_child_autofree(BuildController.new())
	controller.setup(_state, _buildings, _actions(), 128) # No terrain picture yet: sight decides (no fog = open).
	var gun: int = _built(BuildingCatalog.GUN)
	var extractor: int = _built(BuildingCatalog.EXTRACTOR, AT + Vector2(0, 10))
	assert_eq(controller.refusal(Vector2(64, 64)), "Too close to the core")
	assert_eq(controller.refusal(AT + Vector2(1, 0)), "Too close to another building")
	assert_eq(controller.refusal(AT + Vector2(1, 0), [gun]), "", "moving buildings don't block themselves")
	assert_eq(controller.refusal(AT + Vector2(30, 0)), "")
	watch_signals(controller)
	controller._set_selection([gun, extractor])
	controller.narrow_selection(BuildingCatalog.EXTRACTOR)
	var slots: Array = get_signal_parameters(controller, "selection_changed")[0]
	assert_eq(slots, [extractor])
	controller.start_relocate()
	assert_true(controller.is_relocating())
	controller.clear_selection()
	assert_false(controller.is_relocating(), "deselecting drops the picked-up buildings")


# The player's actions over this test's state and buildings (the controller acts through them).
func _actions() -> PlayerActions:
	var actions: PlayerActions = autofree(PlayerActions.new())
	actions.setup(_state, _buildings, 128)
	return actions
