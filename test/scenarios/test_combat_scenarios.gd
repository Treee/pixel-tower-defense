extends ScenarioTest
## Fighting in a real game: turrets get ammo through the network and kill what comes, an
## undefended core gets hurt, kills drop rubble. Elements and damage per hit are tested on
## still targets in test_target_scenarios.gd.

const GUN_SPOT: Vector2 = Vector2(20, 0)
## Where test enemies appear: east of the core, in the gun's reach (gun range 20).
const SPAWN_SPOT: Vector2 = Vector2(36, 0)


# A finished gun east of the core with ammo in it.
func _armed_gun() -> int:
	var slot: int = place_built(GUN_SPOT, BuildingCatalog.GUN)
	assert_ne(slot, BuildingLayout.NO_BUILDING, "the gun fits")
	var armed: bool = await run_until(func() -> bool: return buildings.info(slot).ammo > 0.0, 20.0)
	assert_true(armed, "the network brought the gun ammo")
	return slot


func test_a_gun_gets_ammo_and_kills_a_group() -> void:
	await start_game()
	await _armed_gun()
	spawn(enemy(), 5, SPAWN_SPOT)
	var all_dead: bool = await run_until(func() -> bool: return kills >= 5, 30.0)
	assert_true(all_dead, "the gun killed all 5 (%d)" % kills)
	assert_eq(core_damage, 0, "none reached the core")
	await run_for(3.0) # Their rubble lies where they died: in the hollow the core picks it up.
	assert_gt(picked_rubble, 0, "kills dropped rubble the core picked up")


func test_an_undefended_core_gets_hurt() -> void:
	await start_game()
	var full: int = run_state.core_hp
	spawn(enemy(), 3, SPAWN_SPOT)
	var hurt: bool = await run_until(func() -> bool: return core_damage > 0, 30.0)
	assert_true(hurt, "enemies reached the core")
	assert_lt(run_state.core_hp, full, "the core lost HP (%d -> %d)" % [full, run_state.core_hp])
