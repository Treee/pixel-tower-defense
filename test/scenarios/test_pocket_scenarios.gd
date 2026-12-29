extends ScenarioTest
## Hazard pockets and den hints (surface world phase 5, 2026-12-22; DESIGN.md "Phase 5
## decisions"): sealed gas stays put until something opens it: a building standing on a floor
## pocket, fire, the horde trampling it, or the rock round a cavity being dug open. The default
## surface map has pockets of both gases that stay sealed on their own, and cracks round its dens.


func _count(area: Rect2i, material: int) -> int:
	var found: int = 0
	for m: int in world.debug_materials(area):
		if m == material:
			found += 1
	return found


## Pixels in [param area] whose deco is one of [param kinds] (variant at least [param min_variant]).
func _deco_count(area: Rect2i, kinds: Array[int], min_variant: int = 0) -> int:
	var found: int = 0
	for d: int in world.debug_deco(area):
		if DecoCatalog.kind_of(d) in kinds and DecoCatalog.variant_of(d) >= min_variant:
			found += 1
	return found


func _area_at(offset: Vector2, half: int) -> Rect2i:
	return Rect2i(Vector2i(core_at + offset) - Vector2i(half, half), Vector2i.ONE * (2 * half + 1))


const POCKETS: Array[int] = [DecoCatalog.POCKET_GAS, DecoCatalog.POCKET_POISON]


func test_floor_pocket_bursts_under_a_building() -> void:
	await start_game()
	var at: Vector2 = Vector2(40.0, 0.0)
	world.debug_stamp_pocket(core_at + at, 5.0, false)
	await run_for(1.0)
	var area: Rect2i = _area_at(at, 14)
	assert_eq(_count(area, PixelMaterial.POISON), 0, "a sealed pocket lets nothing out")
	assert_gt(_deco_count(area, POCKETS), 40, "the pocket is there")
	place_built(at, BuildingCatalog.TRANSMITTER)
	await run_for(1.0)
	var gas: int = _count(area, PixelMaterial.POISON)
	gut.p("poison after a building stood on the pocket: %d px, pocket left %d px" % [gas, _deco_count(area, POCKETS)])
	assert_gt(gas, 20, "the pocket burst into poison gas")
	assert_eq(_deco_count(area, POCKETS), 0, "the whole pocket burst")
	assert_gt(_deco_count(area, [DecoCatalog.STAIN_POISON]), 20, "it left a stain")


func test_rock_pocket_bursts_when_dug_open() -> void:
	await start_game()
	var at: Vector2 = Vector2(-45.0, 0.0)
	world.paint(Vector2i(core_at + at), 9, PixelMaterial.STONE)
	world.debug_stamp_pocket(core_at + at, 4.0, true)
	await run_for(1.0)
	var area: Rect2i = _area_at(at, 20)
	assert_eq(_count(area, PixelMaterial.EXPLOSIVE), 0, "sealed in rock")
	# Dig a channel in from the east, up to the cavity's rim.
	for x: int in range(-30, -41, -1):
		world.paint(Vector2i(core_at + Vector2(x, 0.0)), 1, PixelMaterial.EMPTY)
	await run_for(1.0)
	var gas: int = _count(area, PixelMaterial.EXPLOSIVE)
	gut.p("explosive gas after digging in: %d px" % gas)
	assert_gt(gas, 20, "the opened cavity let its gas out")
	assert_eq(_deco_count(area, POCKETS), 0, "the whole cavity burst")


func test_fire_sets_off_a_gas_pocket() -> void:
	await start_game()
	var at: Vector2 = Vector2(0.0, 45.0)
	world.debug_stamp_pocket(core_at + at, 5.0, true)
	await run_for(0.5)
	world.paint(Vector2i(core_at + at + Vector2(6.0, 0.0)), 1, PixelMaterial.FIRE)
	await run_for(1.5)
	var area: Rect2i = _area_at(at, 10)
	var scorched: int = _deco_count(area, [DecoCatalog.SCORCH])
	gut.p("scorched after the spark: %d px, gas left %d px" % [scorched, _count(area, PixelMaterial.EXPLOSIVE)])
	assert_eq(_deco_count(area, POCKETS), 0, "the pocket burst")
	assert_gt(scorched, 40, "the gas blew up")


func test_horde_tramples_a_pocket() -> void:
	await start_game()
	var at: Vector2 = Vector2(55.0, 0.0)
	world.debug_stamp_pocket(core_at + at, 6.0, false)
	await run_for(0.5)
	spawn_horde(300, Vector2(85.0, 0.0))
	var area: Rect2i = _area_at(at, 12)
	var burst: bool = await run_until(func() -> bool: return _deco_count(area, POCKETS) == 0, 20.0)
	assert_true(burst, "the stream crossing it set the pocket off")


func test_surface_map_has_sealed_pockets_and_den_cracks() -> void:
	await start_game(false)
	var whole: Rect2i = Rect2i(0, 0, world_px, world_px)
	var gas_pockets: int = _deco_count(whole, [DecoCatalog.POCKET_GAS])
	var poison_pockets: int = _deco_count(whole, [DecoCatalog.POCKET_POISON])
	var glowing: int = _deco_count(whole, [DecoCatalog.DEN_CRACK], 4)
	gut.p("pocket pixels: gas %d, poison %d; glowing den cracks %d px" % [gas_pockets, poison_pockets, glowing])
	assert_gt(gas_pockets, 100, "explosive pockets on the map")
	assert_gt(poison_pockets, 100, "poison pockets on the map")
	assert_gt(glowing, 50, "cracks glow round the sleeping dens")
	await run_for(3.0)
	var left: int = _deco_count(whole, POCKETS)
	gut.p("pocket pixels after 3 s: %d of %d" % [left, gas_pockets + poison_pockets])
	assert_gt(left, (gas_pockets + poison_pockets) * 0.97, "pockets stay sealed on their own")


## A row of guns, the west half standing on explosive pockets (issue #4): the gas they let out
## meets a spark and takes that half; the guns past it stay whole.
func test_a_gas_pocket_blows_up_part_of_a_base() -> void:
	await start_game()
	const ROW_Y: float = 45.0
	for x: float in [-30.0, -18.0]:
		world.debug_stamp_pocket(core_at + Vector2(x, ROW_Y), 6.5, true)
	await run_for(0.5)
	var on_pocket: Array[int] = []
	var clear: Array[int] = []
	for x: float in [-32.0, -24.0, -16.0]:
		on_pocket.append(place_built(Vector2(x, ROW_Y), BuildingCatalog.GUN))
	for x: float in [30.0, 38.0, 46.0]:
		clear.append(place_built(Vector2(x, ROW_Y), BuildingCatalog.GUN))
	assert_false(on_pocket.has(BuildingLayout.NO_BUILDING) or clear.has(BuildingLayout.NO_BUILDING), "all guns stand")
	await run_for(0.5)
	assert_eq(_deco_count(_area_at(Vector2(-24.0, ROW_Y), 16), POCKETS), 0, "the guns burst both pockets")
	assert_eq(_lost_hp(on_pocket), 0.0, "gas alone does no harm")
	# The spark falls in the gap between two guns, so any harm comes from the gas.
	for y: int in range(-3, 4):
		world.paint(Vector2i(core_at + Vector2(-28.0, ROW_Y + y)), 0, PixelMaterial.FIRE)
	var worst: float = 0.0
	var lowest: float = INF # Any one gun's HP: a wrecked one is rebuilt within the test.
	for step: int in 60:
		await run_for(0.1)
		worst = maxf(worst, _lost_hp(on_pocket))
		for slot: int in on_pocket:
			lowest = minf(lowest, buildings.hp_of(slot))
	gut.p("HP lost: %.1f of %.1f on the pockets, %.1f clear of them" % [worst,
		BuildingCatalog.HP[BuildingCatalog.GUN] * on_pocket.size(), _lost_hp(clear)])
	assert_eq(_count(_area_at(Vector2(-24.0, ROW_Y), 10), PixelMaterial.EXPLOSIVE), 0, "the gas went off")
	assert_eq(_lost_hp(clear), 0.0, "the guns past it are whole")
	assert_gt(worst, 10.0, "the blast hurt the guns on the pockets")
	assert_gt(lowest, 0.0, "a pocket doesn't wreck a healthy gun")


func _lost_hp(slots: Array[int]) -> float:
	var lost: float = 0.0
	for slot: int in slots:
		lost += BuildingCatalog.HP[BuildingCatalog.GUN] - buildings.hp_of(slot)
	return lost


# --- Vents (#42) ---

func test_a_vent_leaks_for_good_and_its_cloud_stays_small() -> void:
	await start_game()
	var spots: Dictionary[int, Vector2] = {
		PixelMaterial.POISON: Vector2(-55.0, 0.0), PixelMaterial.EXPLOSIVE: Vector2(55.0, 0.0)}
	world.place_vent(Vector2i(core_at + spots[PixelMaterial.POISON]), VentSpot.Gas.POISON)
	world.place_vent(Vector2i(core_at + spots[PixelMaterial.EXPLOSIVE]), VentSpot.Gas.EXPLOSIVE)
	await run_for(30.0)
	for material: int in spots:
		var early: int = _count(_area_at(spots[material], 35), material)
		assert_gt(early, 3, "material %d leaks" % material)
	await run_for(45.0)
	for material: int in spots:
		var late: int = _count(_area_at(spots[material], 35), material)
		gut.p("material %d after 75 s: %d px" % [material, late])
		assert_between(late, 3, 80, "material %d still leaks, and fades" % material)


func test_a_vent_outlasts_its_pocket() -> void:
	await start_game()
	var at: Vector2 = Vector2(0.0, 45.0)
	world.place_vent(Vector2i(core_at + at), VentSpot.Gas.EXPLOSIVE, 6.0)
	var area: Rect2i = _area_at(at, 20)
	await run_for(10.0)
	assert_gt(_deco_count(area, POCKETS), 60, "leaking doesn't burst the pocket round the vent")
	world.paint(Vector2i(core_at + at + Vector2(7.0, 0.0)), 1, PixelMaterial.FIRE)
	await run_for(3.0)
	assert_eq(_deco_count(area, POCKETS), 0, "fire set the pocket off")
	assert_eq(_deco_count(area, [DecoCatalog.VENT_GAS]), 21, "the vent is whole")
	assert_true(await run_until(func() -> bool: return _count(area, PixelMaterial.EXPLOSIVE) > 0, 20.0), "it leaks again")


func test_a_vent_in_rock_opens_when_dug() -> void:
	await start_game()
	var at: Vector2 = Vector2(-45.0, 0.0)
	world.paint(Vector2i(core_at + at), 9, PixelMaterial.STONE)
	await run_for(0.2)
	world.place_vent(Vector2i(core_at + at), VentSpot.Gas.POISON, 4.0)
	await run_for(5.0)
	var area: Rect2i = _area_at(at, 20)
	assert_eq(_count(area, PixelMaterial.POISON), 0, "sealed in rock")
	for x: int in range(-30, -41, -1):
		world.paint(Vector2i(core_at + Vector2(x, 0.0)), 1, PixelMaterial.EMPTY)
	await run_for(1.0)
	assert_gt(_count(area, PixelMaterial.POISON), 20, "the cavity burst")
	assert_eq(_count(_area_at(at, 1), PixelMaterial.STONE), 0, "the vent's throat is open")


func test_only_an_extractor_is_built_on_a_vent() -> void:
	await start_game()
	var at: Vector2 = core_at + Vector2(40.0, 0.0)
	world.place_vent(Vector2i(at), VentSpot.Gas.POISON)
	await run_for(2.5)
	run_state.add(ResourceCatalog.RUBBLE, 1000, "Test")
	assert_eq(actions.refusal(at), "Only an extractor goes on a vent")
	assert_eq(actions.build(at + Vector2(4.0, 0.0), BuildingCatalog.GUN), BuildingLayout.NO_BUILDING, "its body would cover the rim")
	assert_false(actions.paint_wall(Vector2i(at)), "no wall either")
	assert_ne(actions.build(at + Vector2(6.0, 0.0), BuildingCatalog.GUN), BuildingLayout.NO_BUILDING, "right beside it is fine")


func test_a_map_places_its_vents() -> void:
	var spot: VentSpot = VentSpot.new()
	spot.offset = Vector2i(30, -20)
	spot.gas = VentSpot.Gas.EXPLOSIVE
	await start_game(true, false, func(_main: Main) -> void:
		var terrain: TerrainSettings = MapSetup.terrain.duplicate()
		terrain.vents = [spot]
		MapSetup.terrain = terrain)
	await run_for(0.5)
	var area: Rect2i = _area_at(Vector2(spot.offset), 2)
	assert_eq(_deco_count(area, [DecoCatalog.VENT_GAS]), 21, "a whole vent, exactly there")


func test_surface_vents_are_whole_and_in_the_same_places() -> void:
	await start_game(false)
	await run_for(0.5)
	var first: Array[Vector2i] = world.debug_deco_spots([DecoCatalog.VENT_GAS, DecoCatalog.VENT_POISON], 4)
	world.regenerate(world.world_seed)
	await run_for(0.5)
	var again: Array[Vector2i] = world.debug_deco_spots([DecoCatalog.VENT_GAS, DecoCatalog.VENT_POISON], 4)
	gut.p("vent spots (4 px cells): %d" % first.size())
	assert_gt(first.size(), 20, "vents on the default map")
	for spot: VentSpot in world.surface_layout.vents:
		var area: Rect2i = _area_at(Vector2(spot.offset), 2)
		assert_eq(_deco_count(area, [DecoCatalog.VENT_GAS, DecoCatalog.VENT_POISON]), 21, "a whole Meadow vent at %s" % spot.offset)
		assert_eq(world.debug_biomes(Rect2i(area.get_center(), Vector2i.ONE))[0], BiomeCatalog.MEADOW, "in the Meadow")
		assert_eq(_count(area, PixelMaterial.STONE), 0, "on open ground")
	first.sort()
	again.sort()
	assert_eq(again, first, "the same seed gives the same vents")
