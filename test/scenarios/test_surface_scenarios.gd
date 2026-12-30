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


func test_every_biome_has_its_own_floor_decoration() -> void:
	await start_game(false)
	var full: Rect2i = Rect2i(0, 0, world_px, world_px)
	var biomes: PackedByteArray = world.debug_biomes(full)
	var deco: PackedByteArray = world.debug_deco(full)
	var ground: PackedByteArray = world.debug_materials(full)
	var floor_px: Array[int] = []
	var decorated: Array[int] = []
	floor_px.resize(BiomeCatalog.count())
	decorated.resize(BiomeCatalog.count())
	var strays: int = 0
	var stray_kinds: Dictionary[int, int] = {}
	for i: int in biomes.size():
		var kind: int = DecoCatalog.kind_of(deco[i])
		var material: int = ground[i]
		if material != PixelMaterial.EMPTY and material != PixelMaterial.GRASS:
			continue
		var id: int = biomes[i]
		floor_px[id] += 1
		if kind == DecoCatalog.NONE or kind in DecoCatalog.HINTS:
			continue # Hints at hidden things (pockets, stains, den cracks) belong to no biome.
		decorated[id] += 1
		if not DecoCatalog.BY_BIOME[id].has(kind):
			strays += 1
			stray_kinds[kind] = stray_kinds.get(kind, 0) + 1
	for id: int in BiomeCatalog.count():
		if floor_px[id] < 2000:
			continue # Too little of this biome on this seed to judge.
		var share: float = decorated[id] / float(floor_px[id])
		gut.p("%s: %.0f%% of %d floor px decorated" % [BiomeCatalog.name_of(id), share * 100.0, floor_px[id]])
		assert_gt(share, 0.05, "%s has floor decoration" % BiomeCatalog.name_of(id))
		assert_lt(share, 0.8, "%s keeps some bare floor" % BiomeCatalog.name_of(id))
	assert_eq(strays, 0, "every deco belongs to its pixel's biome (strays by kind: %s)" % stray_kinds)


func test_fire_leaves_scorch_marks() -> void:
	arena = 192
	await start_game()
	var spot: Vector2i = Vector2i(core_at) + Vector2i(40, 0)
	var area: Rect2i = Rect2i(spot - Vector2i(4, 4), Vector2i(9, 9))
	for value: int in world.debug_deco(area):
		assert_eq(DecoCatalog.kind_of(value), DecoCatalog.NONE, "the blank arena starts bare")
	world.paint(spot, 4, PixelMaterial.FIRE) # Lights about half the brush's ~50 cells.
	await run_for(3.0)
	var scorched: int = 0
	for value: int in world.debug_deco(area):
		if DecoCatalog.kind_of(value) == DecoCatalog.SCORCH:
			scorched += 1
	assert_gt(scorched, 10, "the burnt ground keeps scorch marks")


func _scorch_strength(area: Rect2i) -> int:
	var total: int = 0
	for value: int in world.debug_deco(area):
		if DecoCatalog.kind_of(value) == DecoCatalog.SCORCH:
			total += DecoCatalog.variant_of(value)
	return total


func test_scorch_marks_fade() -> void:
	arena = 192
	await start_game()
	var spot: Vector2i = Vector2i(core_at) + Vector2i(40, 0)
	var area: Rect2i = Rect2i(spot - Vector2i(4, 4), Vector2i(9, 9))
	world.paint(spot, 4, PixelMaterial.FIRE)
	await run_for(2.0) # The fire burns out, leaving fresh marks.
	var fresh: int = _scorch_strength(area)
	await run_for(30.0)
	var later: int = _scorch_strength(area)
	gut.p("scorch strength %d fresh, %d after 30 s" % [fresh, later])
	assert_gt(fresh, 0, "the fire left marks")
	assert_clearly_more(fresh, later, 1.15, "scorch marks fade")


# Noise is off as a trial (DESIGN.md "Enemy flow"): building and digging change nothing about
# the nests, and the overlay isn't offered.
func test_noise_is_off() -> void:
	await start_game(false, true)
	var nests: NestDirector = main.nest_director
	assert_true(await run_until(func() -> bool: return not nests.sources().is_empty(), 10.0), "a nest is open")
	for i: int in 4:
		assert_ne(place_built(Vector2(20.0 + 8.0 * i, 20.0), BuildingCatalog.GUN), BuildingLayout.NO_BUILDING, "a gun is built")
	await run_for(3.0)
	assert_null(main.map_overlays.layer(&"noise"), "no Noise overlay")
	assert_eq(main.noise.noise_at(core_at + Vector2(20, 20)), 0.0, "building made no noise")
	for slot: int in nests.sources():
		assert_eq(nests.rate_of(slot), 1.0, "nest %d at its normal rate" % slot)
		assert_eq(waves.rate_of_nest(slot), 1.0, "and so does its stream")
	assert_eq(waves.surge_clock(), 1.0, "surges keep their normal clock")


# The flow starts almost at once (user, 2026-12-30; #79): the first enemies are on the map within
# seconds, and nobody has to wait long for them to reach the core.
func test_the_flow_starts_early() -> void:
	for map_seed: int in SEEDS:
		await start_game(false, true, Callable(), -1.0, map_seed)
		game_time = 0.0
		var hit: Array[float] = [-1.0]
		var on_map: float = -1.0
		while hit[0] < 0.0 and game_time < 180.0:
			await next_frame()
			if on_map < 0.0 and waves.alive() > 0:
				on_map = game_time
			if core_damage > 0:
				hit[0] = game_time
		var near: float = INF
		for slot: int in main.nest_director.sources():
			near = minf(near, main.nest_director.position_of(slot).distance_to(core_at))
		gut.p("seed %d: first enemy on the map at %.0f s, at the core at %.0f s; nearest nest %d px out"
			% [map_seed, on_map, hit[0], roundi(near)])
		assert_between(on_map, 0.0, 30.0, "seed %d: the first enemies set off early" % map_seed)
		assert_gt(hit[0], 0.0, "seed %d: they reach an undefended core" % map_seed)
		main.queue_free()
		main = null
		await get_tree().process_frame
		await get_tree().process_frame
