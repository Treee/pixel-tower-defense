extends ScenarioTest
## The Fire refinery's aura (user, 2026-12-21; roster step 3), across the whole game: the network
## fills the refinery with fuel, turrets within its aura get Fire charges and set enemies
## burning, the Sprayer turns flamethrower; out of the aura, shots stay plain.

const TURRET_SPOT: Vector2 = Vector2(20, 0)
## 8 px north of the turret: inside the aura, and still linked to the core.
const REFINERY_SPOT: Vector2 = Vector2(20, -8)
const TARGET: Vector2 = Vector2(28, 0)


# A finished refinery at REFINERY_SPOT, waited on until the network brought it fuel.
func _fuelled_refinery() -> int:
	var slot: int = place_built(REFINERY_SPOT, BuildingCatalog.REFINERY)
	assert_ne(slot, BuildingLayout.NO_BUILDING, "the refinery fits")
	var fuelled: bool = await run_until(func() -> bool: return buildings.info(slot).ammo >= 2.0, 20.0)
	assert_true(fuelled, "the network brought the refinery fuel")
	return slot


# A finished turret of [param kind] at TURRET_SPOT, waited on until it has ammo.
func _armed(kind: int) -> int:
	var slot: int = place_built(TURRET_SPOT, kind)
	assert_ne(slot, BuildingLayout.NO_BUILDING, "the turret fits")
	var armed: bool = await run_until(func() -> bool: return buildings.info(slot).ammo > 0.0, 20.0)
	assert_true(armed, "the network brought the turret ammo")
	return slot


# A still multipixel at TARGET, followed by the probe.
func _target(level: int = 400) -> void:
	await spawn_still(enemy(EnemyCatalog.MULTIPIXEL, ElementCatalog.NONE, 5), TARGET, level)
	assert_true(await follow_enemy(TARGET), "the target is in sight")


func test_a_turret_in_the_aura_sets_enemies_burning() -> void:
	await start_game()
	var refinery: int = await _fuelled_refinery()
	var gun: int = await _armed(BuildingCatalog.GUN)
	var charged: bool = await run_until(func() -> bool: return buildings.element_shots_of(gun) > 0.0, 3.0)
	assert_true(charged, "the aura gave the gun Fire charges")
	assert_eq(world.turret_element(gun), ElementCatalog.FIRE)
	await _target()
	await run_until(func() -> bool: return followed_had(StatusCatalog.BURNING), 3.0)
	assert_true(followed_had(StatusCatalog.BURNING), "Fire shots set it burning")
	gut.p("refinery fuel left: %.1f, gun charges: %.1f" % [buildings.info(refinery).ammo,
		buildings.element_shots_of(gun)])


func test_without_a_refinery_shots_stay_plain() -> void:
	await start_game()
	await _armed(BuildingCatalog.GUN)
	await _target()
	await run_for(2.0)
	assert_gt(followed_hits().size(), 0, "the gun hit it")
	assert_false(followed_had(StatusCatalog.BURNING), "plain shots don't burn")


func test_the_sprayer_in_the_aura_throws_flames() -> void:
	await start_game()
	await _fuelled_refinery()
	var sprayer: int = await _armed(BuildingCatalog.FLAME)
	await run_until(func() -> bool: return buildings.element_shots_of(sprayer) > 0.0, 3.0)
	await _target()
	await run_until(func() -> bool: return followed_had(StatusCatalog.BURNING), 3.0)
	assert_true(followed_had(StatusCatalog.BURNING), "the flames set it burning")
	assert_false(followed_had(StatusCatalog.WET), "no water while it has Fire charges")
	await run_for(0.5) # A few more bursts of flame on the ground.
	var center: Vector2i = Vector2i((core_at + TARGET).floor())
	var ground: PackedByteArray = world.debug_materials(Rect2i(center - Vector2i(12, 6), Vector2i(16, 12)))
	assert_gt(ground.count(PixelMaterial.FIRE), 0, "fire on the ground in the cone")


# --- Every element, not only Fire (issue #2) ---

# A refinery set to [param element] the way the player does it (PlayerActions) and a turret of
# [param kind] in its aura, waited on until the turret carries that element with charges.
func _charged(kind: int, element: int) -> int:
	var refinery: int = await _fuelled_refinery()
	actions.set_refinery_element(refinery, element)
	var turret: int = await _armed(kind)
	var charged: bool = await run_until(func() -> bool:
		return world.turret_element(turret) == element and buildings.element_shots_of(turret) > 0.0, 5.0)
	assert_true(charged, "the aura gave the turret %s charges" % ElementCatalog.AMMO_NAMES[element])
	return turret


# A [param kind] in an aura of [param element] leaves [param status] on the enemy it hits, and
# nothing burns.
func _check_status(kind: int, element: int, status: int) -> void:
	await start_game()
	await _charged(kind, element)
	await _target()
	await run_until(func() -> bool: return followed_had(status), 6.0)
	assert_true(followed_had(status), "%s with %s: %s" % [BuildingCatalog.NAMES[kind],
		ElementCatalog.AMMO_NAMES[element], StatusCatalog.NAMES[status]])
	assert_false(followed_had(StatusCatalog.BURNING), "no fire from another element")


func test_a_frost_aura_chills() -> void:
	await _check_status(BuildingCatalog.GUN, ElementCatalog.FROST, StatusCatalog.CHILLED)


func test_an_acid_aura_corrodes() -> void:
	await _check_status(BuildingCatalog.GUN, ElementCatalog.ACID, StatusCatalog.CORRODED)


func test_a_poison_aura_poisons() -> void:
	await _check_status(BuildingCatalog.GUN, ElementCatalog.POISON, StatusCatalog.POISONED)


func test_a_lightning_aura_hits_wet_enemies_harder() -> void:
	await start_game()
	await _charged(BuildingCatalog.GUN, ElementCatalog.ELECTRIC)
	await _target()
	await run_for(2.0)
	var dry: Array[float] = followed_hits()
	world.debug_set_status(followed_index(), StatusCatalog.WET, 30.0)
	await run_for(0.5) # Shots fired at the dry enemy land.
	var before: int = followed_hits().size()
	await run_for(2.0)
	var wet: Array[float] = followed_hits().slice(before)
	assert_gt(dry.size(), 0, "hit it dry")
	assert_gt(wet.size(), 0, "hit it wet")
	if dry.is_empty() or wet.is_empty():
		return
	dry.sort()
	wet.sort()
	assert_clearly_more(wet[wet.size() / 2], dry[dry.size() / 2], 1.3, "lightning on a wet enemy against a dry one")


func test_the_drill_carries_a_refinerys_element() -> void:
	await _check_status(BuildingCatalog.RAIL, ElementCatalog.ACID, StatusCatalog.CORRODED)


# The Charge's element travels with its blast (#27), and only Fire and plain shells leave fire.
func test_the_charge_carries_a_refinerys_element() -> void:
	var expected: Dictionary[int, int] = {ElementCatalog.ACID: StatusCatalog.CORRODED,
		ElementCatalog.FROST: StatusCatalog.CHILLED, ElementCatalog.POISON: StatusCatalog.POISONED}
	await start_game()
	await _charged(BuildingCatalog.MORTAR, ElementCatalog.ACID)
	await _target()
	var refinery: int = buildings.layout.slot_at(core_at + REFINERY_SPOT)
	for element: int in expected:
		actions.set_refinery_element(refinery, element)
		var status: int = expected[element]
		await run_until(func() -> bool: return followed_had(status), 8.0)
		assert_true(followed_had(status), "Charge with %s: %s" % [ElementCatalog.AMMO_NAMES[element],
			StatusCatalog.NAMES[status]])
	assert_false(followed_had(StatusCatalog.BURNING), "no fire from another element")


# Most pixels of fire seen at once round the target over [param seconds].
func _most_fire(seconds: float) -> int:
	var area: Rect2i = Rect2i(Vector2i((core_at + TARGET).floor()) - Vector2i(10, 10), Vector2i(21, 21))
	var most: int = 0
	for i: int in int(seconds / 0.1):
		await run_for(0.1)
		most = maxi(most, world.debug_materials(area).count(PixelMaterial.FIRE))
	return most


func test_a_frost_charge_leaves_no_fire_and_spares_our_buildings() -> void:
	await start_game()
	await _charged(BuildingCatalog.MORTAR, ElementCatalog.FROST)
	var neighbor: int = place_built(TARGET + Vector2(0, 6), BuildingCatalog.GUN)
	assert_ne(neighbor, BuildingLayout.NO_BUILDING, "the gun beside the target fits")
	await _target()
	assert_eq(await _most_fire(4.0), 0, "Frost blasts leave no fire")
	assert_true(followed_had(StatusCatalog.CHILLED), "the Charge hit the target")
	assert_eq(buildings.hp_of(neighbor), BuildingCatalog.HP[BuildingCatalog.GUN], "the blasts spare the gun beside it")


func test_a_plain_charge_leaves_no_element() -> void:
	await start_game()
	await _armed(BuildingCatalog.MORTAR)
	await _target()
	await run_for(4.0)
	assert_gt(followed_hits().size(), 0, "the Charge hit it")
	assert_gt(await _most_fire(4.0), 0, "a plain blast still leaves fire")
	for status: int in [StatusCatalog.CORRODED, StatusCatalog.CHILLED, StatusCatalog.POISONED]:
		assert_false(followed_had(status), "plain blasts leave no %s" % StatusCatalog.NAMES[status])


func test_a_lightning_charge_hits_wet_enemies_harder() -> void:
	await start_game()
	await _charged(BuildingCatalog.MORTAR, ElementCatalog.ELECTRIC)
	await _target()
	await run_for(4.0)
	var dry: Array[float] = followed_hits()
	world.debug_set_status(followed_index(), StatusCatalog.WET, 30.0)
	await run_for(0.5)
	var before: int = followed_hits().size()
	await run_for(4.0)
	var wet: Array[float] = followed_hits().slice(before)
	assert_gt(dry.size(), 0, "hit it dry")
	assert_gt(wet.size(), 0, "hit it wet")
	if dry.is_empty() or wet.is_empty():
		return
	# The biggest loss in a tick is the blast itself; the fire after it does far less.
	assert_clearly_more(wet.max(), dry.max(), 1.3, "a lightning blast on a wet enemy against a dry one")


func test_the_charge_carries_its_element_to_the_horde() -> void:
	await start_game()
	run_state.core_hp = 100000000
	await _charged(BuildingCatalog.MORTAR, ElementCatalog.ACID)
	spawn_horde(600, Vector2(50, 0), 60)
	var area: Rect2i = Rect2i(Vector2i(core_at) + Vector2i(0, -40), Vector2i(80, 80))
	var most: Array[int] = [0]
	await run_until(func() -> bool:
		most[0] = maxi(most[0], world.debug_horde_status(area)["corroded"])
		return most[0] > 0, 8.0)
	assert_gt(most[0], 0, "the blast corroded the horde (%d px)" % most[0])


func test_the_emitter_carries_a_refinerys_element() -> void:
	await _check_status(BuildingCatalog.PULSE, ElementCatalog.ACID, StatusCatalog.CORRODED)


func test_the_sprayer_with_frost_freezes_what_it_wets() -> void:
	await _check_status(BuildingCatalog.FLAME, ElementCatalog.FROST, StatusCatalog.FROZEN)


func test_changing_the_refinerys_element_changes_the_shots() -> void:
	await start_game()
	var gun: int = await _charged(BuildingCatalog.GUN, ElementCatalog.FROST)
	await _target()
	await run_until(func() -> bool: return followed_had(StatusCatalog.CHILLED), 3.0)
	assert_true(followed_had(StatusCatalog.CHILLED), "Frost first")
	var refinery: int = buildings.layout.slot_at(core_at + REFINERY_SPOT)
	actions.set_refinery_element(refinery, ElementCatalog.POISON)
	await run_until(func() -> bool: return followed_had(StatusCatalog.POISONED), 5.0)
	assert_eq(world.turret_element(gun), ElementCatalog.POISON)
	assert_true(followed_had(StatusCatalog.POISONED), "then Poison, with the same turret")
