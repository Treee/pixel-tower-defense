extends GutTest
## Debug sandbox tools: saved map files, the spawn controller's enemy groups, sandbox mode.

const TEST_PATH: String = "user://test_maps/round_trip.pxmap"


func after_all() -> void:
	DirAccess.remove_absolute(TEST_PATH)
	DirAccess.remove_absolute(TEST_PATH.get_base_dir())


func test_generator_settings_survive_a_round_trip() -> void:
	var terrain: TerrainSettings = TerrainSettings.new()
	terrain.tunnel_count = 2
	terrain.cocoon_size = 0.65
	terrain.ore_richness = 0.1
	var copy: TerrainSettings = MapFile.dict_to_terrain(MapFile.terrain_to_dict(terrain))
	assert_eq(copy.tunnel_count, 2)
	assert_almost_eq(copy.cocoon_size, 0.65, 0.0001)
	assert_almost_eq(copy.ore_richness, 0.1, 0.0001)


func test_unknown_settings_are_skipped() -> void:
	var copy: TerrainSettings = MapFile.dict_to_terrain({"tunnel_count": 3, "no_such_setting": 7})
	assert_eq(copy.tunnel_count, 3)


func test_a_saved_map_reads_back_the_same() -> void:
	var terrain: TerrainSettings = TerrainSettings.new()
	terrain.tunnel_count = 1
	var world: PackedByteArray = PackedByteArray([1, 2, 3, 4, 16, 0, 0, 0])
	var heights: PackedByteArray = PackedByteArray([9, 8, 7, 6])
	var biome: PackedByteArray = PackedByteArray([2, 255])
	var deco: PackedByteArray = PackedByteArray([0, 17])
	assert_eq(MapFile.write(TEST_PATH, MapFile.meta(terrain, 1234, 50.0, 512), world, heights, biome, deco), OK)
	var saved: Dictionary = MapFile.read(TEST_PATH)
	assert_eq(saved["world"], world)
	assert_eq(saved["heights"], heights)
	assert_eq(saved["biome"], biome)
	assert_eq(saved["deco"], deco)
	var info: Dictionary = saved["meta"]
	assert_eq(info["seed"], 1234)
	assert_eq(info["size"], 512)
	assert_almost_eq(float(info["hollow"]), 50.0, 0.0001)
	assert_eq(MapFile.dict_to_terrain(info["terrain"]).tunnel_count, 1)


func test_a_map_saved_before_biomes_reads_with_no_biome() -> void:
	var info: Dictionary = MapFile.meta(TerrainSettings.new(), 7, 50.0, 512)
	var file: FileAccess = FileAccess.open_compressed(TEST_PATH, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	file.store_var(info)
	file.store_var(PackedByteArray([1, 0, 0, 0]))
	file.store_var(PackedByteArray([5, 5, 5, 5]))
	file.close()
	var saved: Dictionary = MapFile.read(TEST_PATH)
	assert_false(saved.is_empty(), "an old map still loads")
	assert_true((saved["biome"] as PackedByteArray).is_empty())
	assert_true((saved["deco"] as PackedByteArray).is_empty())


func test_a_missing_map_reads_as_empty() -> void:
	assert_true(MapFile.read("user://test_maps/none.pxmap").is_empty())


func test_spawn_groups_never_shrink_below_their_kind() -> void:
	var group: EnemyVariant = SpawnTools.make_variant(EnemyCatalog.MULTIPIXEL, 12, 1, ElementCatalog.FIRE,
		EnemyVariant.FAST | EnemyVariant.SAPPER, 25)
	assert_eq(group.size, EnemyCatalog.SIZES[EnemyCatalog.MULTIPIXEL])
	assert_eq(group.level, 12)
	assert_eq(group.count, 25)
	assert_eq(group.element, ElementCatalog.FIRE)
	assert_true(group.has(EnemyVariant.FAST) and group.has(EnemyVariant.SAPPER))
	assert_false(group.has(EnemyVariant.BOSS))


func test_spawn_places_map_to_spawn_modes() -> void:
	assert_eq(SpawnTools.spawn_mode(0), GpuWorld.SpawnMode.SITES)
	assert_eq(SpawnTools.spawn_mode(1), GpuWorld.SpawnMode.EDGES)
	assert_eq(SpawnTools.spawn_mode(2), GpuWorld.SpawnMode.POINT)


func test_sandbox_stops_waves_and_resumes_with_a_break() -> void:
	var director: WaveDirector = autofree(WaveDirector.new())
	director.start()
	director.set_sandbox(true)
	assert_eq(director.phase, WaveDirector.Phase.STOPPED)
	director.skip_break()
	assert_eq(director.wave, 0, "no wave starts in sandbox mode")
	director.set_sandbox(false)
	assert_eq(director.phase, WaveDirector.Phase.BREAK)


func test_map_setup_clears() -> void:
	MapSetup.map_seed = 5
	MapSetup.map_path = "user://x.pxmap"
	MapSetup.clear()
	assert_eq(MapSetup.map_seed, -1)
	assert_eq(MapSetup.map_path, "")
	assert_null(MapSetup.terrain)
