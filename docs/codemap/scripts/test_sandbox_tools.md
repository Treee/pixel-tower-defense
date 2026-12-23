# test_sandbox_tools

`test/unit/test_sandbox_tools.gd` · extends `GutTest`

Debug sandbox tools: saved map files, the spawn controller's enemy groups, sandbox mode.

## Constants

`TEST_PATH: String = "user://test_maps/round_trip.pxmap"`

## Methods

- `after_all() -> void`
- `test_generator_settings_survive_a_round_trip() -> void`
- `test_unknown_settings_are_skipped() -> void`
- `test_a_saved_map_reads_back_the_same() -> void`
- `test_a_map_saved_before_biomes_reads_with_no_biome() -> void`
- `test_a_missing_map_reads_as_empty() -> void`
- `test_spawn_groups_never_shrink_below_their_kind() -> void`
- `test_spawn_places_map_to_spawn_modes() -> void`
- `test_sandbox_stops_waves_and_resumes_with_a_break() -> void`
- `test_map_setup_clears() -> void`

## Uses

[ElementCatalog](ElementCatalog.md), [EnemyCatalog](EnemyCatalog.md), [EnemyVariant](EnemyVariant.md), [GpuWorld](GpuWorld.md), [MapFile](MapFile.md), [MapSetup](MapSetup.md), [SpawnTools](SpawnTools.md), [TerrainSettings](TerrainSettings.md), [WaveDirector](WaveDirector.md)
