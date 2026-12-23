# MapFile

`game/tools/map_file.gd` · extends `RefCounted`

Saved maps (debug map builder): the world's cells, heights, biomes and floor decoration exactly as they were, plus what made the map (generator settings, seed, hollow radius), so spawns still find the tunnels. One compressed file per map, in user://maps by default.

## Constants

`VERSION: int = 1`, `FOLDER: String = "user://maps"`, `EXTENSION: String = "pxmap"`

## Methods

- `static meta(terrain: TerrainSettings, map_seed: int, hollow: float, size: int) -> Dictionary`: What a map file stores besides the pictures: the generator *terrain*, *map_seed*, the hollow radius and the world size.
- `static write(path: String, info: Dictionary, world: PackedByteArray, heights: PackedByteArray, biome: PackedByteArray, deco: PackedByteArray = PackedByteArray()) -> Error`: Writes a map; *world*, *heights*, *biome* and *deco* are the GPU images' bytes.
- `static read(path: String) -> Dictionary`: Reads a map: {"meta": Dictionary, "world": PackedByteArray, "heights": PackedByteArray, "biome": PackedByteArray, "deco": PackedByteArray}, or an empty Dictionary if the file is missing or not a map of this version. A map saved before biomes or deco has them empty (GpuWorld.load_world fills them in).
- `static terrain_to_dict(terrain: TerrainSettings) -> Dictionary`: The generator settings as plain values (only the exported settings).
- `static dict_to_terrain(values: Dictionary) -> TerrainSettings`: New generator settings from `terrain_to_dict()`'s values (unknown names are skipped).

## Uses

[TerrainSettings](TerrainSettings.md)

## Used by

[GpuWorld](GpuWorld.md), [Main](Main.md), [MapTools](MapTools.md)

## Tested by

[test_sandbox_tools](test_sandbox_tools.md)
