extends ScenarioTest
## Enemy status (user, 2026-12-21; build order step 2): the per-enemy status buffer, the
## Sprayer's wet and push-back, and what a turret's element field does to the enemies it hits.
## Here elements are set on the turret directly with plenty of charges
## (GpuWorld.set_turret_element + add_element_shots; refinery auras are in
## test_refinery_scenarios.gd), and statuses with no source yet by GpuWorld.debug_set_status.

const TURRET_SPOT: Vector2 = Vector2(20, 0)
## 8 px east of the turret: in every turret's reach, inside the Sprayer's cone.
const TARGET: Vector2 = Vector2(28, 0)


# A finished turret of [param kind] at TURRET_SPOT firing [param element], waited on until the
# network brought ammo.
func _armed(kind: int, element: int = ElementCatalog.NONE) -> int:
	var slot: int = place_built(TURRET_SPOT, kind)
	assert_ne(slot, BuildingLayout.NO_BUILDING, "the turret fits")
	world.set_turret_element(slot, element)
	if element != ElementCatalog.NONE:
		world.add_element_shots(slot, 1.0e9)
	var armed: bool = await run_until(func() -> bool: return buildings.info(slot).ammo > 0.0, 20.0)
	assert_true(armed, "the network brought the turret ammo")
	return slot


# A still multipixel at TARGET at wave [param level]'s HP, followed by the probe. At level 400 it
# outlasts any turret here, but its HP (~1e5) is too big for float precision to show small
# losses (a 0.01 tick reads as 0.0156): over-time tests use a low level.
func _target(level: int = 400) -> void:
	await spawn_still(enemy(EnemyCatalog.MULTIPIXEL, ElementCatalog.NONE, 5), TARGET, level)
	assert_true(await follow_enemy(TARGET), "the target is in sight")


func _median(values: Array[float]) -> float:
	var sorted: Array[float] = values.duplicate()
	sorted.sort()
	return sorted[sorted.size() / 2] if not sorted.is_empty() else 0.0


func test_the_sprayer_wets_and_pushes_enemies_back() -> void:
	await start_game()
	await _target()
	await _armed(BuildingCatalog.FLAME)
	await run_for(2.0)
	var start: Vector2 = followed_positions[0]
	var now: Vector2 = followed_positions[followed_positions.size() - 1]
	gut.p("target moved from %s to %s" % [start - core_at, now - core_at])
	assert_true(followed_had(StatusCatalog.WET), "the spray wet it")
	assert_gt(now.x - start.x, 2.0, "pushed away from the nozzle (east)")


func test_frost_chills_a_dry_enemy_and_freezes_a_wet_one() -> void:
	await start_game()
	await _target()
	await _armed(BuildingCatalog.GUN, ElementCatalog.FROST)
	await run_for(1.0)
	assert_true(followed_had(StatusCatalog.CHILLED), "frost hits chill")
	assert_false(followed_had(StatusCatalog.FROZEN), "a dry enemy doesn't freeze")
	var mark: int = followed_statuses.size()
	world.debug_set_status(followed_index(), StatusCatalog.WET, 5.0)
	await run_for(1.0)
	assert_true(followed_had(StatusCatalog.WET, mark), "wet")
	assert_true(followed_had(StatusCatalog.FROZEN, mark), "frost on a wet enemy freezes it")


func test_fire_shots_burn_on_after_the_turret_is_gone() -> void:
	await start_game()
	await _target(30)
	var slot: int = await _armed(BuildingCatalog.GUN, ElementCatalog.FIRE)
	await run_until(func() -> bool: return followed_had(StatusCatalog.BURNING), 3.0)
	assert_true(followed_had(StatusCatalog.BURNING), "fire shots set it burning")
	var sold: Array[int] = [slot]
	actions.sell(sold)
	await run_for(0.3) # Shots already in the damage buffer land.
	var before: float = followed_hp[followed_hp.size() - 1]
	await run_for(1.0)
	var after: float = followed_hp[followed_hp.size() - 1]
	gut.p("HP lost to burning in 1 s with no turret: %.2f" % (before - after))
	assert_almost_eq(before - after, 1.0, 0.2, "it burns on at 1 HP/s")


func test_wet_puts_burning_out() -> void:
	await start_game()
	await _target()
	world.debug_set_status(followed_index(), StatusCatalog.BURNING, 10.0)
	await run_for(0.5)
	assert_true(followed_had(StatusCatalog.BURNING), "burning")
	world.debug_set_status(followed_index(), StatusCatalog.WET, 2.0)
	await run_for(0.2)
	var last: int = followed_statuses[followed_statuses.size() - 1]
	assert_eq(last & (1 << StatusCatalog.BURNING), 0, "water put it out")


func test_corroded_enemies_take_more_damage() -> void:
	await start_game()
	await _target()
	await _armed(BuildingCatalog.GUN)
	await run_for(2.0)
	var plain: float = _median(followed_hits())
	var mark: int = followed_hp.size()
	world.debug_set_status(followed_index(), StatusCatalog.CORRODED, 30.0)
	await run_for(2.0)
	var hits: Array[float] = []
	for i: int in range(mark + 1, followed_hp.size()):
		var lost: float = followed_hp[i - 1] - followed_hp[i]
		if lost > 0.001:
			hits.append(lost)
	var corroded: float = _median(hits)
	gut.p("hit plain %.3f, corroded %.3f" % [plain, corroded])
	assert_almost_eq(corroded / plain, 1.25, 0.05, "corroded takes 25% more")


func test_poison_wears_hp_down_and_runs_out() -> void:
	await start_game()
	await _target(10)
	await run_until(func() -> bool: return not followed_hp.is_empty(), 1.0)
	assert_gt(followed_hp[0], 3.0, "enough HP to outlast the poison")
	world.debug_set_status(followed_index(), StatusCatalog.POISONED, 2.0)
	await run_for(3.0)
	var lost: float = followed_hp[0] - followed_hp[followed_hp.size() - 1]
	gut.p("HP lost to 2 s of poison: %.2f of %.1f" % [lost, followed_hp[0]])
	assert_almost_eq(lost, 1.2, 0.25, "0.6 HP/s for 2 s")
	var last: int = followed_statuses[followed_statuses.size() - 1]
	assert_eq(last & (1 << StatusCatalog.POISONED), 0, "the poison ran out")
