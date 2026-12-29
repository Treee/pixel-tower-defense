extends ScenarioTest
## Extractors on gas vents (#45; DESIGN.md "Extractor on gas vents"): built through the player's
## rules, they stop the leak and pay rubble; sold or wrecked, the vent leaks again, and a wreck lets
## out a burst of gas.

const SPOTS: Dictionary[int, Vector2] = {
	PixelMaterial.POISON: Vector2(-30.0, 0.0), PixelMaterial.EXPLOSIVE: Vector2(30.0, 0.0)}


func _area(offset: Vector2, half: int = 20) -> Rect2i:
	return Rect2i(Vector2i(core_at + offset) - Vector2i(half, half), Vector2i.ONE * (2 * half + 1))


func _gas(material: int, half: int = 20) -> int:
	return world.debug_materials(_area(SPOTS[material], half)).count(material)


func _pockets(offset: Vector2) -> int:
	var found: int = 0
	for d: int in world.debug_deco(_area(offset)):
		if DecoCatalog.kind_of(d) in [DecoCatalog.POCKET_GAS, DecoCatalog.POCKET_POISON]:
			found += 1
	return found


# A vent of each gas over a sealed pocket, waited on until the masks know them.
func _start_with_vents(pocket: float = 5.0) -> void:
	await start_game()
	run_state.add(ResourceCatalog.RUBBLE, 1000, "Test")
	world.place_vent(Vector2i(core_at + SPOTS[PixelMaterial.POISON]), VentSpot.Gas.POISON, pocket)
	world.place_vent(Vector2i(core_at + SPOTS[PixelMaterial.EXPLOSIVE]), VentSpot.Gas.EXPLOSIVE, pocket)
	await run_for(2.5)


# The spot of a vent's middle pixel.
func _middle(material: int) -> Vector2:
	return (core_at + SPOTS[material]).floor() + Vector2(0.5, 0.5)


func test_built_on_a_vent_it_pays_and_stops_the_leak() -> void:
	await _start_with_vents()
	assert_eq(actions.build(_middle(PixelMaterial.POISON) + Vector2(1, 0), BuildingCatalog.EXTRACTOR),
		BuildingLayout.NO_BUILDING, "not beside the middle")
	assert_eq(actions.build(core_at + Vector2(0, 40), BuildingCatalog.EXTRACTOR), BuildingLayout.NO_BUILDING, "not on plain ground")
	var slots: Array[int] = []
	for material: int in SPOTS:
		slots.append(actions.build(_middle(material), BuildingCatalog.EXTRACTOR))
		assert_ne(slots[-1], BuildingLayout.NO_BUILDING, "fits on the vent of %d" % material)
	assert_true(await run_until(func() -> bool: return slots.all(buildings.layout.is_built), 20.0), "both get built")
	await run_for(0.5)
	for material: int in SPOTS:
		assert_eq(_pockets(SPOTS[material]), 0, "the pocket drained")
		assert_lt(_gas(material), 60, "without bursting")
	var before: int = run_state.amount_of(ResourceCatalog.RUBBLE)
	await run_for(10.0)
	var made: int = run_state.amount_of(ResourceCatalog.RUBBLE) - before
	gut.p("rubble in 10 s: %d" % made)
	assert_almost_eq(made, 30, 3, "2/s from explosive gas and 1/s from poison")
	# What leaked before thins out (~17 s on average) and nothing comes after it.
	await run_for(90.0)
	for material: int in SPOTS:
		assert_lt(_gas(material, 35), 4, "no more leak of %d" % material)


func test_sold_the_vent_leaks_again() -> void:
	await _start_with_vents(0.0)
	var slot: int = place_built(SPOTS[PixelMaterial.POISON], BuildingCatalog.EXTRACTOR)
	assert_ne(slot, BuildingLayout.NO_BUILDING)
	await run_for(0.5)
	world.paint(Vector2i(_middle(PixelMaterial.POISON)), 30, PixelMaterial.EMPTY) # What leaked before.
	await run_for(8.0)
	assert_eq(_gas(PixelMaterial.POISON, 35), 0, "sealed while it stands")
	actions.sell([slot] as Array[int])
	assert_true(await run_until(func() -> bool: return _gas(PixelMaterial.POISON) > 2, 15.0), "leaks again")


func test_wrecked_it_lets_out_a_burst_that_fades() -> void:
	await _start_with_vents(0.0)
	for material: int in SPOTS:
		var slot: int = place_built(SPOTS[material], BuildingCatalog.EXTRACTOR)
		assert_ne(slot, BuildingLayout.NO_BUILDING)
		await run_for(0.5)
		var before: int = _gas(material)
		buildings.ruin(slot)
		await run_for(0.3)
		var after: int = _gas(material)
		gut.p("gas %d: %d px before, %d after" % [material, before, after])
		assert_gt(after, before + 50, "a burst of gas %d" % material)
	run_state.spend(run_state.amount_of(ResourceCatalog.RUBBLE), ResourceCatalog.RUBBLE, "Test")
	await run_for(60.0)
	for material: int in SPOTS:
		assert_lt(_gas(material, 35), 80, "the burst of %d fades" % material)
