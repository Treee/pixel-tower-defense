extends ScenarioTest
## The Drill's beam as it is drawn (user, 2026-12-28, #28): one continuous beam, not a line that
## flashes with the damage pulses, and gone at once when there is nothing to hold it on.

const DRILL_AT: Vector2 = Vector2(20, 0)
## A big body 8 px from the Drill: its near edge leaves a stretch of open beam to look at.
const TARGET_AT: Vector2 = Vector2(28, 0)
## Tough enough to live through a test.
const TOUGH_LEVEL: int = 400


# How bright the beam is near the Drill (GpuWorld.debug_glow; 0 = no beam).
func _beam() -> int:
	var near: Rect2i = Rect2i(Vector2i(core_at + DRILL_AT) - Vector2i(5, 5), Vector2i(11, 11))
	var brightest: int = 0
	for glow: int in world.debug_glow(near):
		brightest = maxi(brightest, glow)
	return brightest


# Columns the beam skips on its way east from the Drill, between the first and last one it lights.
func _holes() -> int:
	var area: Rect2i = Rect2i(Vector2i(core_at + DRILL_AT) + Vector2i(3, -12), Vector2i(18, 25))
	var glow: PackedInt32Array = world.debug_glow(area)
	var lit: Array[int] = []
	for x: int in area.size.x:
		for y: int in area.size.y:
			if glow[y * area.size.x + x] > 0:
				lit.append(x)
				break
	return lit[-1] - lit[0] + 1 - lit.size() if not lit.is_empty() else 0


# The beam's brightness on each of the next [param frames] ticks.
func _watch(frames: int) -> Array[int]:
	var seen: Array[int] = []
	for i: int in frames:
		await next_frame()
		seen.append(_beam())
	return seen


# A Drill that has just lit its beam on a still enemy of [param level], [param size] px big (0 =
# the kind's own size); returns its slot.
func _drill_on_target(level: int, size: int = 5) -> int:
	await start_game()
	await spawn_still(enemy(EnemyCatalog.MULTIPIXEL, ElementCatalog.NONE, size), TARGET_AT, level)
	var slot: int = place_built(DRILL_AT, BuildingCatalog.RAIL)
	assert_gt(slot, BuildingLayout.NO_BUILDING, "the Drill stands")
	assert_true(await run_until(func() -> bool: return _beam() > 0, 20.0), "the beam lights")
	return slot


func test_the_beam_stays_lit_and_gets_whiter_on_one_enemy() -> void:
	await _drill_on_target(TOUGH_LEVEL)
	var early: Array[int] = await _watch(30)
	await run_for(3.0)
	var late: Array[int] = await _watch(30)
	gut.p("first half second %s\nafter 3 s %s" % [early, late])
	assert_eq(early.count(0) + late.count(0), 0, "lit on every tick")
	assert_gt(late.min(), early.max(), "and whiter once it has ramped up")


func test_the_beam_stays_lit_while_it_digs() -> void:
	await start_game()
	var block: Rect2i = Rect2i(Vector2i(core_at + DRILL_AT) + Vector2i(6, -10), Vector2i(12, 21))
	for y: int in block.size.y:
		for x: int in block.size.x:
			world.paint(block.position + Vector2i(x, y), 0, PixelMaterial.STONE)
	await run_for(0.2)
	actions.mark_stone(block, true)
	assert_gt(place_built(DRILL_AT, BuildingCatalog.RAIL), BuildingLayout.NO_BUILDING, "the Drill stands")
	assert_true(await run_until(func() -> bool: return _beam() > 0, 20.0), "the beam lights")
	var unlit: int = 0
	var holes: int = 0
	for i: int in 120:
		await next_frame()
		unlit += 1 if _beam() == 0 else 0
		holes += _holes()
	gut.p("digging for 120 ticks: %d unlit, %d holes" % [unlit, holes])
	assert_eq(unlit, 0, "lit on every tick")
	assert_eq(holes, 0, "and without holes")


func test_the_beam_goes_out_the_tick_its_target_dies() -> void:
	await _drill_on_target(1, 0)
	var died: bool = await run_until(func() -> bool: return world.debug_living_agents().is_empty(), 20.0)
	gut.p("alive %s, kills %d" % [world.debug_living_agents(), kills])
	assert_true(died, "the Drill killed it")
	assert_eq(_beam(), 0, "no beam on a dead enemy")


func test_the_beam_goes_out_when_the_drill_runs_dry() -> void:
	var slot: int = await _drill_on_target(TOUGH_LEVEL)
	await run_for(1.0)
	world.add_ammo(slot, -10000.0)
	var seen: Array[int] = await _watch(3)
	gut.p("magazine emptied: %s" % [seen])
	assert_has(seen, 0, "no beam without ammo")


func test_the_beam_goes_out_while_the_drill_is_dark() -> void:
	# An electric enemy against the Drill dies in its beam and darkens it; the tough one behind
	# is still there to shoot at.
	await start_game()
	await spawn_still(enemy(EnemyCatalog.MULTIPIXEL, ElementCatalog.NONE, 5), TARGET_AT + Vector2(3, 0), TOUGH_LEVEL)
	await spawn_still(enemy(EnemyCatalog.MULTIPIXEL, ElementCatalog.ELECTRIC), DRILL_AT + Vector2(4, 0))
	var slot: int = place_built(DRILL_AT, BuildingCatalog.RAIL)
	assert_true(await run_until(func() -> bool: return buildings.is_dark(slot), 20.0), "the EMP hit the Drill")
	await run_for(0.3)
	var seen: Array[int] = await _watch(10)
	assert_true(buildings.is_dark(slot), "still dark")
	assert_eq(seen.max(), 0, "no beam while dark")
	assert_true(await run_until(func() -> bool: return _beam() > 0, 10.0), "it lights again afterwards")
