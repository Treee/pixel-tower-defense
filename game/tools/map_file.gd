class_name MapFile
extends RefCounted
## Saved maps (debug map builder): the world's cells, heights, biomes and floor decoration exactly as they were, plus
## what made the map (generator settings, seed, hollow radius), so spawns still find the
## tunnels. One compressed file per map, in user://maps by default.

const VERSION: int = 1
const FOLDER: String = "user://maps"
const EXTENSION: String = "pxmap"


## What a map file stores besides the pictures: the generator [param terrain], [param map_seed],
## the hollow radius and the world size.
static func meta(terrain: TerrainSettings, map_seed: int, hollow: float, size: int) -> Dictionary:
	return {
		"version": VERSION, "size": size, "seed": map_seed, "hollow": hollow,
		"terrain": terrain_to_dict(terrain),
	}


## Writes a map; [param world], [param heights], [param biome] and [param deco] are the GPU
## images' bytes.
static func write(path: String, info: Dictionary, world: PackedByteArray, heights: PackedByteArray,
		biome: PackedByteArray, deco: PackedByteArray = PackedByteArray()) -> Error:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file: FileAccess = FileAccess.open_compressed(path, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if file == null:
		return FileAccess.get_open_error()
	file.store_var(info)
	file.store_var(world)
	file.store_var(heights)
	file.store_var(biome)
	file.store_var(deco)
	file.close()
	return OK


## Reads a map: {"meta": Dictionary, "world": PackedByteArray, "heights": PackedByteArray,
## "biome": PackedByteArray, "deco": PackedByteArray}, or an empty Dictionary if the file is
## missing or not a map of this version. A map saved before biomes or deco has them empty
## (GpuWorld.load_world fills them in).
static func read(path: String) -> Dictionary:
	var file: FileAccess = FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if file == null:
		return {}
	var info: Variant = file.get_var()
	var world: Variant = file.get_var()
	var heights: Variant = file.get_var()
	var biome: Variant = file.get_var() if file.get_position() < file.get_length() else PackedByteArray()
	var deco: Variant = file.get_var() if file.get_position() < file.get_length() else PackedByteArray()
	file.close()
	if not (info is Dictionary and world is PackedByteArray and heights is PackedByteArray):
		return {}
	if info.get("version", 0) != VERSION:
		return {}
	if not biome is PackedByteArray:
		biome = PackedByteArray()
	if not deco is PackedByteArray:
		deco = PackedByteArray()
	return {"meta": info, "world": world, "heights": heights, "biome": biome, "deco": deco}


## The generator settings as plain values (only the exported settings).
static func terrain_to_dict(terrain: TerrainSettings) -> Dictionary:
	var values: Dictionary = {}
	for property: Dictionary in terrain.get_property_list():
		if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and property.usage & PROPERTY_USAGE_STORAGE:
			values[property.name] = terrain.get(property.name)
	return values


## New generator settings from [method terrain_to_dict]'s values (unknown names are skipped).
static func dict_to_terrain(values: Dictionary) -> TerrainSettings:
	var terrain: TerrainSettings = TerrainSettings.new()
	for key: Variant in values:
		if str(key) in terrain:
			terrain.set(str(key), values[key])
	return terrain

