extends ScenarioTest
## Rock hardness tiers (build order step 4, 2026-12-21; DESIGN.md "Hardness tiers"): stone
## comes as soft dirt (2 HP a pixel), stone (4) or hard rock (12). The cave world grows harder
## with distance from the core, and the same turret digs dirt fastest and hard rock slowest.

## A block east of the core, a gun between it and the core (as in test_dig_scenarios.gd).
const BLOCK_AT: Vector2 = Vector2(30.0, 0.0)
const BLOCK_HALF: int = 4
const GUN_AT: Vector2 = Vector2(14.0, 0.0)


func _paint_block(hardness: int) -> Rect2i:
	var center: Vector2i = Vector2i(core_at + BLOCK_AT)
	var block: Rect2i = Rect2i(center - Vector2i(BLOCK_HALF, BLOCK_HALF), Vector2i.ONE * (2 * BLOCK_HALF + 1))
	var value: int = PixelMaterial.STONE | (hardness << PixelMaterial.HARDNESS_SHIFT)
	for y: int in block.size.y:
		for x: int in block.size.x:
			world.paint(block.position + Vector2i(x, y), 0, value)
	return block


func _count(area: Rect2i, material: int) -> int:
	var found: int = 0
	for m: int in world.debug_materials(area):
		if m == material:
			found += 1
	return found


## Stone pixels a gun digs out of a marked block of [param hardness] in [param seconds].
func _dug(hardness: int, seconds: float) -> int:
	await start_game()
	var block: Rect2i = _paint_block(hardness)
	await run_for(0.2)
	for cell: int in world.debug_cells(block):
		assert_eq(PixelMaterial.hardness_of(cell), hardness, "painted with its hardness")
		break
	actions.mark_stone(block, true)
	var before: int = _count(block, PixelMaterial.STONE)
	assert_gt(place_built(GUN_AT, BuildingCatalog.GUN), BuildingLayout.NO_BUILDING, "the gun stands")
	await run_for(seconds)
	var dug: int = before - _count(block, PixelMaterial.STONE)
	gut.p("%s: dug %d of %d" % [PixelMaterial.stone_name(hardness), dug, before])
	return dug


func test_dirt_digs_fastest_and_hard_rock_slowest() -> void:
	var dirt: int = await _dug(PixelMaterial.HARD_DIRT, 15.0)
	var stone: int = await _dug(PixelMaterial.HARD_STONE, 15.0)
	var hard: int = await _dug(PixelMaterial.HARD_ROCK, 15.0)
	assert_gt(stone, 0, "the gun digs stone")
	assert_clearly_more(dirt, stone, 1.4, "dirt (2 HP) digs much faster than stone (4 HP)")
	assert_clearly_more(stone, hard, 1.8, "stone digs much faster than hard rock (12 HP)")


## Shares of dirt and hard rock among the stone cells of [param area].
func _tier_shares(area: Rect2i) -> Vector2:
	var stone: int = 0
	var dirt: int = 0
	var hard: int = 0
	for cell: int in world.debug_cells(area):
		if cell & 0xFF != PixelMaterial.STONE:
			continue
		stone += 1
		match PixelMaterial.hardness_of(cell):
			PixelMaterial.HARD_DIRT:
				dirt += 1
			PixelMaterial.HARD_ROCK:
				hard += 1
	return Vector2(dirt, hard) / maxf(stone, 1.0)


func test_the_cave_world_hardens_away_from_the_core() -> void:
	await start_game(false)
	await run_for(0.2)
	var size: int = world.world_size
	# A band round the hollow's shell, and the map's four outer corners (inside the bedrock).
	var near: Rect2i = Rect2i(Vector2i(core_at) - Vector2i(80, 80), Vector2i(160, 160))
	var near_shares: Vector2 = _tier_shares(near)
	var far_shares: Vector2 = Vector2.ZERO
	var corner: int = size / 6
	for at: Vector2i in [Vector2i(8, 8), Vector2i(size - 8 - corner, 8), Vector2i(8, size - 8 - corner),
			Vector2i(size - 8 - corner, size - 8 - corner)]:
		far_shares += _tier_shares(Rect2i(at, Vector2i(corner, corner))) * 0.25
	gut.p("near the core: dirt %.0f%%, hard %.0f%%; far corners: dirt %.0f%%, hard %.0f%%"
		% [near_shares.x * 100.0, near_shares.y * 100.0, far_shares.x * 100.0, far_shares.y * 100.0])
	assert_gt(near_shares.x, far_shares.x + 0.2, "much more dirt near the core")
	assert_gt(far_shares.y, near_shares.y + 0.2, "much more hard rock far out")
	assert_gt(far_shares.y, 0.3, "the far reaches are mostly hard")
