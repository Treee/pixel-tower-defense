extends ScenarioTest
## Misses chip rock (build order step 4; DESIGN.md "Erosion kept slow"): a gun bullet that
## misses and stops at stone wears that pixel, marked or not, so a fight against a rock face
## slowly breaks it. Guns that hit at once (bullets off) leave unmarked rock alone.

## An unmarked block of stone east of the core, guns between it and the core, and the
## enemies coming out of the block's face so the guns fire toward the stone. Several guns:
## when one bullet kills a swarm the others aimed at it fly on, as in a real fight.
const BLOCK_AT: Vector2 = Vector2(32.0, 0.0)
const BLOCK_HALF: int = 4
const GUNS_AT: Array[Vector2] = [Vector2(14.0, -7.0), Vector2(14.0, 0.0), Vector2(14.0, 7.0), Vector2(8.0, 0.0)]
const SPAWN_AT: Vector2 = Vector2(25.0, 0.0)
## A stone pixel's hit points (ROCK_HP_STONE in common.glslinc).
const ROCK_HP_STONE: float = 4.0


func _paint_block(back: float) -> Rect2i:
	var center: Vector2i = Vector2i(core_at + BLOCK_AT + Vector2(back, 0.0))
	var block: Rect2i = Rect2i(center - Vector2i(BLOCK_HALF, BLOCK_HALF), Vector2i.ONE * (2 * BLOCK_HALF + 1))
	for y: int in block.size.y:
		for x: int in block.size.x:
			world.paint(block.position + Vector2i(x, y), 0, PixelMaterial.STONE)
	return block


func _count(area: Rect2i, material: int) -> int:
	var found: int = 0
	for m: int in world.debug_materials(area):
		if m == material:
			found += 1
	return found


## Damage (rock hit points: worn plus broken) guns fighting swarms that walk out of the
## block's face one by one does to the block in [param seconds], with bullets on or off. The
## block stands [param back] px farther east than usual (the swarms still appear at SPAWN_AT).
func _rock_damage_in_a_fight(bullets: bool, seconds: float, back: float = 0.0) -> float:
	await start_game()
	world.bullets = bullets
	var block: Rect2i = _paint_block(back)
	await run_for(0.2)
	var before: int = _count(block, PixelMaterial.STONE)
	for at: Vector2 in GUNS_AT:
		assert_gt(place_built(at, BuildingCatalog.GUN), BuildingLayout.NO_BUILDING, "the gun stands")
	# One swarm at a time: the bullets that didn't kill it have only the stone behind it.
	var every: float = 0.5
	for i: int in int(seconds / every):
		spawn(enemy(EnemyCatalog.SWARM), 1, SPAWN_AT)
		await run_for(every)
	var left: int = _count(block, PixelMaterial.STONE)
	var worn: float = world.debug_rock_wear(block)
	gut.p("bullets %s, block %+.0f px: stone %d -> %d, %.2f HP worn into the rest, kills %d"
		% [bullets, back, before, left, worn, kills])
	return worn + (before - left) * ROCK_HP_STONE


func test_missed_bullets_chip_unmarked_stone() -> void:
	assert_gt(await _rock_damage_in_a_fight(true, 24.0), 0.0, "misses wore the stone")


func test_instant_hits_leave_unmarked_stone() -> void:
	assert_eq(await _rock_damage_in_a_fight(false, 12.0), 0.0, "no bullets, no chipping")


## Momentum (user, 2026-12-21): past its gun's reach a bullet slows and weakens, so strays
## chip rock far behind the fight much less than rock right behind it. The far block's face is
## about 50 px from the guns, deep in the fade; the near one about 15 px, at full power.
func test_strays_chip_far_rock_less() -> void:
	var near: float = await _rock_damage_in_a_fight(true, 24.0)
	var far: float = await _rock_damage_in_a_fight(true, 24.0, 34.0)
	assert_gt(near, 0.0, "strays chip the rock right behind the fight")
	assert_clearly_more(near, far, 1.6, "and far less the rock far behind it (near vs far wear)")
