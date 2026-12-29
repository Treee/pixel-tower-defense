extends ScenarioTest
## Fighting in a real game: turrets get ammo through the network and kill what comes, an
## undefended core gets hurt, kills drop rubble. The enemies are pixel horde Swarm, as waves send
## them (phase D). Elements and damage per hit are tested on
## still targets in test_target_scenarios.gd.

const GUN_SPOT: Vector2 = Vector2(20, 0)
## A second gun beside it: one alone kills about 3 of a group before the rest get past it.
const SECOND_GUN_SPOT: Vector2 = Vector2(20, 10)
## Where test enemies appear: east of the core, in the gun's reach (gun range 20).
const SPAWN_SPOT: Vector2 = Vector2(36, 0)


# A finished gun at [param spot] with ammo in it.
func _armed_gun(spot: Vector2) -> int:
	var slot: int = place_built(spot, BuildingCatalog.GUN)
	assert_ne(slot, BuildingLayout.NO_BUILDING, "the gun fits")
	var armed: bool = await run_until(func() -> bool: return buildings.info(slot).ammo > 0.0, 20.0)
	assert_true(armed, "the network brought the gun ammo")
	return slot


func test_guns_get_ammo_and_kill_a_group() -> void:
	await start_game()
	await _armed_gun(GUN_SPOT)
	await _armed_gun(SECOND_GUN_SPOT)
	spawn_horde(5, SPAWN_SPOT)
	# The spawn shares 5 over a small ring by chance: count what came.
	var all_dead: bool = await run_until(func() -> bool:
		return world.horde_spawned_total > 0 and kills >= world.horde_spawned_total, 30.0)
	assert_true(all_dead, "the guns killed all %d (%d)" % [world.horde_spawned_total, kills])
	assert_eq(core_damage, 0, "none reached the core")
	# Horde kills drop their rubble as piles where they die (the core's pickup is off in tests).
	var lane: Rect2i = Rect2i(Vector2i(core_at) + Vector2i(0, -12), Vector2i(48, 24))
	var piles: int = 0
	for material: int in world.debug_materials(lane):
		piles += 1 if material == PixelMaterial.RUBBLE else 0
	assert_gt(piles, 0, "kills left rubble piles in the lane")


func test_an_undefended_core_gets_hurt() -> void:
	await start_game()
	var full: int = run_state.core_hp
	await run_for(0.5) # A spawn queued before the map is made would be cleared with it.
	spawn_horde(6, SPAWN_SPOT)
	var hurt: bool = await run_until(func() -> bool: return core_damage > 0, 30.0)
	assert_true(hurt, "enemies reached the core")
	assert_lt(run_state.core_hp, full, "the core lost HP (%d -> %d)" % [full, run_state.core_hp])
