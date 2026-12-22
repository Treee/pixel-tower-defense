extends ScenarioTest
## The surface world (main.tscn's default map since 2026-12-22; DESIGN.md "Surface world and
## biomes"): biome regions on the GPU match the plan, Meadow round the core, and every nest
## stands in a clearing on open ground with a path to the core, on a few seeds.

const SEEDS: Array[int] = [4242, 11, 987]


func before_each() -> void:
	arena = 0 # The full map.


func _nests_reach_the_core(map_seed: int) -> void:
	await start_game(false, false, Callable(), -1.0, map_seed)
	assert_not_null(world.surface_layout, "the surface world has its plan")
	var nests: NestDirector = main.nest_director
	var all_open: bool = await run_until(func() -> bool:
		return not nests.placed().is_empty() and nests.sources().size() == nests.placed().size(), 10.0)
	assert_true(all_open, "seed %d: every nest has a path to the core (%d of %d open)"
		% [map_seed, nests.sources().size(), nests.placed().size()])
	for slot: int in nests.placed():
		var at: Vector2i = Vector2i(nests.position_of(slot))
		var ground: PackedByteArray = world.debug_materials(Rect2i(at - Vector2i(3, 3), Vector2i(7, 7)))
		for material: int in ground:
			assert_false(PixelMaterial.is_solid(material) or material == PixelMaterial.WATER,
				"seed %d: nest %d stands on open, dry ground" % [map_seed, slot])


func test_nests_reach_the_core_seed_a() -> void:
	await _nests_reach_the_core(SEEDS[0])


func test_nests_reach_the_core_seed_b() -> void:
	await _nests_reach_the_core(SEEDS[1])


func test_nests_reach_the_core_seed_c() -> void:
	await _nests_reach_the_core(SEEDS[2])


func test_biomes_on_the_map_follow_the_plan() -> void:
	await start_game(false)
	var layout: SurfaceLayout = world.surface_layout
	# Round the core: all Meadow.
	for id: int in world.debug_biomes(Rect2i(Vector2i(core_at) - Vector2i(40, 40), Vector2i(80, 80))):
		assert_eq(id, BiomeCatalog.MEADOW)
	# Each region's seed point (away from borders, the GPU's bent borders aside) has its biome.
	var matched: int = 0
	var counted: int = 0
	var found: Dictionary[int, bool] = {}
	for i: int in layout.region_count():
		var at: Vector2i = Vector2i(layout.seeds[i])
		if at.x < 0 or at.y < 0 or at.x >= world_px or at.y >= world_px:
			continue
		var id: int = world.debug_biomes(Rect2i(at, Vector2i.ONE))[0]
		found[id] = true
		counted += 1
		if id == layout.biomes[i]:
			matched += 1
	gut.p("%d of %d region seeds show their own biome; biomes seen: %s" % [matched, counted, found.keys()])
	assert_gt(matched, counted * 0.8, "the GPU's regions follow the plan")
	assert_false(found.has(BiomeCatalog.CLASSIC), "every pixel has a biome")
