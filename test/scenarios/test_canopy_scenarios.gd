extends ScenarioTest
## Tree crowns (surface world phase 4, 2026-12-22; DESIGN.md "Phase 4 as built"): crowns grow
## round the trunks on the map (painted ones too) and go when their trunk is dug out. Looks only,
## so this checks where crowns are, not how they look (that's an MCP look).


func _area_at(offset: Vector2, half: int) -> Rect2i:
	return Rect2i(Vector2i(core_at + offset) - Vector2i(half, half), Vector2i.ONE * (2 * half + 1))


func test_crowns_grow_round_painted_trunks() -> void:
	await start_game()
	assert_eq(world.debug_canopy_share(_area_at(Vector2.ZERO, 90)), 0.0, "a blank arena has no crowns")
	world.paint(Vector2i(core_at + Vector2(40.0, 0.0)), 1, PixelMaterial.WOOD)
	await run_for(0.2)
	var round_trunk: float = world.debug_canopy_share(_area_at(Vector2(40.0, 0.0), 5))
	var far: float = world.debug_canopy_share(_area_at(Vector2(-40.0, 0.0), 5))
	gut.p("crown cover round the trunk %.2f, far from it %.2f" % [round_trunk, far])
	assert_gt(round_trunk, 0.6, "a crown covers the ground round the trunk")
	assert_eq(far, 0.0, "no crown far from any trunk")


func test_a_dug_out_trunk_loses_its_crown() -> void:
	await start_game()
	var trunk: Rect2i = _area_at(Vector2(30.0, 0.0), 1)
	world.paint(trunk.get_center(), 1, PixelMaterial.WOOD)
	await run_for(0.2)
	var crown: Rect2i = _area_at(Vector2(30.0, 0.0), 5)
	var before: float = world.debug_canopy_share(crown)
	actions.mark_stone(trunk.grow(1), true)
	assert_gt(place_built(Vector2(14.0, 0.0), BuildingCatalog.GUN), BuildingLayout.NO_BUILDING, "the gun stands")
	var dug: bool = await run_until(func() -> bool: return world.debug_canopy_share(crown) == 0.0, 20.0)
	gut.p("crown cover %.2f before digging, %.2f after" % [before, world.debug_canopy_share(crown)])
	assert_gt(before, 0.6, "the trunk had a crown")
	assert_true(dug, "the crown went with the trunk")
