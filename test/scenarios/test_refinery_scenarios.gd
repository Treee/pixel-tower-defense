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
