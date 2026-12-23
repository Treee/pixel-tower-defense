extends ScenarioTest
## Still targets (2026-12-16): enemies that never move (EnemyVariant.still), placed exactly, so a
## test controls who stands where: a line for the Drill's beam, a ring round a fire enemy for
## its burning ground, an acid enemy against a gun. One enemy's HP per tick is read through the
## world probe (follow_enemy), so damage per hit is measured, not guessed from kill counts.

const TURRET_SPOT: Vector2 = Vector2(20, 0)
## A line straight east of the turret, 4 px apart: in the gun's reach (23).
const LINE: Array[Vector2] = [Vector2(26, 0), Vector2(30, 0), Vector2(34, 0), Vector2(38, 0)]
## A line in the Drill's shorter reach (18): 5-14 px from it, 3 px apart.
const DRILL_LINE: Array[Vector2] = [Vector2(25, 0), Vector2(28, 0), Vector2(31, 0), Vector2(34, 0)]
## A fire multipixel just inside the gun's reach (20 px), with neighbors just outside it (over
## 23 px) but inside its burning ground (radius 5 for a 2 px body). The burning ground fills
## about 85% of its disk, so a neighbor or two may stand on a cell that didn't catch.
## (2026-12-23: 3 px farther out, with the gun's reach 20 -> 23.)
const FIRE_SPOT: Vector2 = Vector2(40, 0)
const NEIGHBOR_SPOTS: Array[Vector2] = [Vector2(44, 0), Vector2(44, 2), Vector2(44, -2), Vector2(43, 3), Vector2(43, -3)]
## A stone disk behind a Drill target at DRILL_LINE[0], on the beam's row (offsets 33-39:
## 13-19 px from the Drill; its beam fades to nothing at 18 px; 2 px farther out since
## 2026-12-23, with the reach 16 -> 18).
const ROCK_CENTER: Vector2 = Vector2(36, 0)
const ROCK_RADIUS: int = 3


# A finished turret of [param kind] at TURRET_SPOT, waited on until the network brought ammo.
func _armed(kind: int) -> int:
	var slot: int = place_built(TURRET_SPOT, kind)
	assert_ne(slot, BuildingLayout.NO_BUILDING, "the turret fits")
	var armed: bool = await run_until(func() -> bool: return buildings.info(slot).ammo > 0.0, 20.0)
	assert_true(armed, "the network brought the turret ammo")
	return slot


# Kills along [param line] by one turret of [param kind]: kill_ticks after all four died (or
# time ran out).
func _line_fight(kind: int, line: Array[Vector2] = LINE) -> Array[int]:
	await start_game()
	for spot: Vector2 in line:
		await spawn_still(enemy(EnemyCatalog.MULTIPIXEL), spot)
	await _armed(kind)
	var all_dead: bool = await run_until(func() -> bool: return kills >= line.size(), 20.0)
	assert_true(all_dead, "%s killed the whole line (%d)" % [BuildingCatalog.NAMES[kind], kills])
	gut.p("%s vs a line of %d: kills per tick %s" % [BuildingCatalog.NAMES[kind], line.size(), kill_ticks])
	var result: Array[int] = kill_ticks.duplicate()
	main.queue_free() # The next fight starts a fresh game.
	await get_tree().process_frame
	return result


func test_a_drill_beam_pierces_a_whole_line() -> void:
	# Every pulse hits every enemy on the line alike, so equal enemies die together.
	var drill: Array[int] = await _line_fight(BuildingCatalog.RAIL, DRILL_LINE)
	assert_eq(drill.max(), DRILL_LINE.size(), "the beam killed the whole line at once")


func test_a_drill_ramps_up_on_one_target() -> void:
	# DESIGN.md "1b numbers": held on one target, the beam climbs from 1x to 4x over 3 s.
	var hits: Array[float] = await _hits_on(BuildingCatalog.RAIL, ElementCatalog.NONE, DRILL_LINE[1], 4.0)
	gut.p("first hits %s, strongest %.3f" % [hits.slice(0, 3), hits.max()])
	assert_almost_eq(hits[1] / hits[0], 1.0, 0.2, "it starts gently")
	assert_almost_eq(hits.max() / hits[0], 4.0, 0.4, "and reaches four times that")


func test_a_drill_beam_bores_into_rock_only_within_its_reach() -> void:
	# A stone disk behind the target, 13-19 px from the Drill. The beam's rock power fades to
	# nothing at its 18 px reach (RAIL_ROCK_POWER), so pulse after pulse it bores the near face,
	# but the pixels at 18 and 19 px stay.
	await start_game()
	world.paint(Vector2i(core_at + ROCK_CENTER), ROCK_RADIUS, PixelMaterial.STONE)
	await get_tree().physics_frame
	await get_tree().physics_frame
	await spawn_still(enemy(EnemyCatalog.MULTIPIXEL), DRILL_LINE[0])
	await _armed(BuildingCatalog.RAIL)
	var shot: bool = await run_until(func() -> bool: return kills >= 1, 10.0)
	assert_true(shot, "the Drill killed the target")
	await get_tree().physics_frame
	var row: Rect2i = Rect2i(Vector2i(core_at + ROCK_CENTER) - Vector2i(ROCK_RADIUS, 0), Vector2i(ROCK_RADIUS * 2 + 1, 1))
	var ground: PackedByteArray = world.debug_materials(row)
	var bored: int = 0
	for material: int in ground:
		bored += 1 if material != PixelMaterial.STONE else 0
	gut.p("rock row after the kill: %s (%d bored)" % [ground, bored])
	assert_ne(ground[0], PixelMaterial.STONE, "the near face was bored")
	assert_eq(ground[ground.size() - 2], PixelMaterial.STONE, "rock 18 px out still stands")
	assert_eq(ground[ground.size() - 1], PixelMaterial.STONE, "and so does rock past the reach")


func test_a_gun_kills_a_line_one_by_one() -> void:
	# The control for the Drill: a bullet stops in the first enemy.
	var gun: Array[int] = await _line_fight(BuildingCatalog.GUN)
	assert_eq(gun.max(), 1, "the gun's kills came one at a time")


static func _name(element: int) -> String:
	return ElementCatalog.NAMES[element] if element != ElementCatalog.NONE else "plain"


# The hits a turret of [param kind] lands on a still 5 px multipixel of [param element] (big enough
# to take many) at [param spot], in [param seconds] from its first hit, read with the probe.
func _hits_on(kind: int, element: int, spot: Vector2, seconds: float) -> Array[float]:
	await start_game()
	await spawn_still(enemy(EnemyCatalog.MULTIPIXEL, element, 5), spot)
	var found: bool = await follow_enemy(spot)
	assert_true(found, "the probe found the target")
	await _armed(kind)
	var hit: bool = await run_until(func() -> bool: return not followed_hits().is_empty(), 10.0)
	assert_true(hit, "the %s hit it" % BuildingCatalog.NAMES[kind])
	await run_for(seconds)
	var hits: Array[float] = followed_hits()
	gut.p("%s on a %s multipixel %.0f px away: %d hits in %.1f s, first %.2f" % [BuildingCatalog.NAMES[kind], _name(element),
		spot.distance_to(TURRET_SPOT), hits.size(), seconds, hits[0] if hit else 0.0])
	main.queue_free() # The next fight starts a fresh game.
	await get_tree().process_frame
	return hits


func test_drill_hits_follow_element_resists() -> void:
	# ElementCatalog.RESIST: fire takes pierce damage x1.5, acid x0.5.
	var plain: Array[float] = await _hits_on(BuildingCatalog.RAIL, ElementCatalog.NONE, DRILL_LINE[1], 0.1)
	var fire: Array[float] = await _hits_on(BuildingCatalog.RAIL, ElementCatalog.FIRE, DRILL_LINE[1], 0.1)
	var acid: Array[float] = await _hits_on(BuildingCatalog.RAIL, ElementCatalog.ACID, DRILL_LINE[1], 0.1)
	assert_almost_eq(fire[0] / plain[0], ElementCatalog.WEAK, 0.05, "fire takes one and a half")
	assert_almost_eq(acid[0] / plain[0], ElementCatalog.RESISTED, 0.05, "acid takes half")


func test_frost_resists_gun_hits() -> void:
	var plain: Array[float] = await _hits_on(BuildingCatalog.GUN, ElementCatalog.NONE, LINE[2], 0.1)
	var frost: Array[float] = await _hits_on(BuildingCatalog.GUN, ElementCatalog.FROST, LINE[2], 0.1)
	assert_almost_eq(frost[0] / plain[0], ElementCatalog.RESISTED, 0.05, "frost takes half from a gun")


func test_a_frost_enemy_close_by_chills_the_gun() -> void:
	# A living frost enemy within 6 px + its body of a building chills it: half fire rate. The
	# near one stands 5 px from the gun's footprint, the far one 13 px.
	var near: Array[float] = await _hits_on(BuildingCatalog.GUN, ElementCatalog.FROST, TURRET_SPOT + Vector2(8, 0), 3.0)
	var far: Array[float] = await _hits_on(BuildingCatalog.GUN, ElementCatalog.FROST, TURRET_SPOT + Vector2(16, 0), 3.0)
	assert_clearly_more(far.size(), near.size(), 1.4, "the chilled gun fired about half as often (unchilled vs chilled hits)")


# A gun kills a still multipixel of [param element] standing against it (its body just clear of the
# 7 px footprint, so a splash reaches the gun); what the gun went through in the next
# [param seconds]: lowest_hp, max_hp, went_dark.
func _dies_against_the_gun(element: int, seconds: float = 6.0) -> Dictionary:
	await start_game()
	var gun: int = await _armed(BuildingCatalog.GUN)
	await spawn_still(enemy(EnemyCatalog.MULTIPIXEL, element), TURRET_SPOT + Vector2(4, 0))
	var shot: bool = await run_until(func() -> bool: return kills >= 1, 10.0)
	assert_true(shot, "the gun killed the %s multipixel" % _name(element))
	var lowest: float = INF
	var dark: bool = false
	var left: float = seconds
	while left > 0.0:
		await next_frame()
		left -= get_process_delta_time()
		lowest = minf(lowest, buildings.hp_of(gun))
		dark = dark or buildings.is_dark(gun)
	var result: Dictionary = {"lowest_hp": lowest, "max_hp": buildings.info(gun).max_hp, "went_dark": dark}
	gut.p("a %s multipixel died against the gun: %s" % [_name(element), result])
	main.queue_free()
	await get_tree().process_frame
	return result


func test_a_plain_death_leaves_the_gun_alone() -> void:
	var plain: Dictionary = await _dies_against_the_gun(ElementCatalog.NONE)
	assert_eq(plain["lowest_hp"], plain["max_hp"], "the gun stayed whole")
	assert_false(plain["went_dark"], "no EMP")


func test_a_fire_death_burns_the_gun() -> void:
	var fire: Dictionary = await _dies_against_the_gun(ElementCatalog.FIRE)
	assert_lt(fire["lowest_hp"], fire["max_hp"], "its burning ground burned the gun")


func test_an_acid_death_corrodes_the_gun() -> void:
	var acid: Dictionary = await _dies_against_the_gun(ElementCatalog.ACID)
	assert_lt(acid["lowest_hp"], acid["max_hp"], "its acid corroded the gun")


func test_an_electric_death_darkens_the_gun() -> void:
	var electric: Dictionary = await _dies_against_the_gun(ElementCatalog.ELECTRIC, 2.0)
	assert_true(electric["went_dark"], "its EMP darkened the gun")


# A gun kills a still fire multipixel whose neighbors of [param element] stand outside the gun's
# reach but inside the burning ground it leaves; returns how many fire pixels its death left and
# how many neighbors died in them.
func _burning_ground(element: int) -> Vector2i:
	await start_game()
	await _armed(BuildingCatalog.GUN)
	for spot: Vector2 in NEIGHBOR_SPOTS:
		await spawn_still(enemy(EnemyCatalog.MULTIPIXEL, element), spot)
	await spawn_still(enemy(EnemyCatalog.MULTIPIXEL, ElementCatalog.FIRE), FIRE_SPOT)
	var shot: bool = await run_until(func() -> bool: return kills >= 1, 10.0)
	assert_true(shot, "the gun killed the fire multipixel")
	await run_for(0.25)
	var area: Rect2i = Rect2i(Vector2i(core_at + FIRE_SPOT) - Vector2i(6, 6), Vector2i(13, 13))
	var fire_cells: int = world.debug_materials(area).count(PixelMaterial.FIRE)
	await run_for(8.0)
	var burned: int = kills - 1
	gut.p("%s neighbors: %d fire pixels, %d of %d burned to death" % [_name(element), fire_cells, burned,
		NEIGHBOR_SPOTS.size()])
	main.queue_free()
	await get_tree().process_frame
	return Vector2i(fire_cells, burned)


# Behavior, not a share (user, 2026-12-21): how many of the five die depends on which cells
# caught, so the test checks that the ground burns, kills, and spares fire enemies.
func test_burning_ground_kills_enemies_standing_in_it() -> void:
	var plain: Vector2i = await _burning_ground(ElementCatalog.NONE)
	var frost: Vector2i = await _burning_ground(ElementCatalog.FROST)
	var fire: Vector2i = await _burning_ground(ElementCatalog.FIRE)
	assert_gt(plain.x, 0, "the fire multipixel's death left burning ground")
	assert_gt(plain.y, 0, "plain multipixels standing in it burned to death")
	assert_gt(frost.y, 0, "frost multipixels standing in it burned to death")
	assert_gt(fire.x, 0, "burning ground lay under the fire multipixels too")
	assert_eq(fire.y, 0, "fire multipixels are immune to it")


func _water_near(center: Vector2, half: int) -> int:
	var area: Rect2i = Rect2i(Vector2i(core_at + center) - Vector2i(half, half), Vector2i(half * 2 + 1, half * 2 + 1))
	var water: int = 0
	for material: int in world.debug_materials(area):
		water += 1 if material == PixelMaterial.WATER else 0
	return water


func test_a_sprayer_wets_the_ground_and_the_water_dries() -> void:
	# DESIGN.md "1b numbers": the Sprayer's water lies a few seconds (no flooded map) and
	# lights no fire.
	await start_game()
	const TARGET: Vector2 = Vector2(28, 0) # 8 px from the Sprayer, inside its 12 px cone.
	await spawn_still(enemy(EnemyCatalog.MULTIPIXEL, ElementCatalog.NONE, 5), TARGET)
	var slot: int = await _armed(BuildingCatalog.FLAME)
	await run_for(2.0)
	var wet: int = _water_near(TARGET - Vector2(4, 0), 8)
	var fire: int = 0
	var area: Rect2i = Rect2i(Vector2i(core_at + TARGET) - Vector2i(12, 8), Vector2i(17, 17))
	for material: int in world.debug_materials(area):
		fire += 1 if material == PixelMaterial.FIRE else 0
	var sold: Array[int] = [slot]
	actions.sell(sold)
	await run_for(6.0)
	var left: int = _water_near(TARGET - Vector2(4, 0), 8)
	gut.p("wet pixels while spraying %d, fire %d, water 6 s after selling %d" % [wet, fire, left])
	assert_gt(wet, 3, "the spray wet the ground")
	assert_eq(fire, 0, "plain spray lights no fire")
	assert_eq(left, 0, "the water dried up")
