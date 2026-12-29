# test_surface_layout

`test/unit/test_surface_layout.gd` · extends `GutTest`

The surface world's plan (SurfaceLayout, user 2026-12-21): biome regions by distance from the core (Meadow round it, harsher farther out) and clearings for nests and dens, spaced apart, the first nests spread round the core, each claimed once.

## Constants

`SIZE: int = 1024`, `HOLLOW: float = 60.0`, `SEEDS: Array[int] = [1, 2, 3, 4, 5]`

## Methods

- `test_the_same_seed_gives_the_same_plan() -> void`
- `test_the_grid_covers_the_map() -> void`
- `test_meadow_all_round_the_core() -> void`
- `test_every_biome_lies_in_its_distance_band() -> void`
- `test_biomes_get_harsher_farther_out() -> void`
- `test_every_biome_shows_up() -> void`
- `test_sites_are_spaced_inside_the_map_and_off_the_plateau() -> void`
- `test_the_first_nests_are_near_and_spread_round_the_core() -> void`
- `test_dens_lie_farther_out_than_the_near_band() -> void`
- `test_sites_are_claimed_once_by_kind_nearest_first() -> void`
- `test_a_nest_claims_a_near_site_in_its_direction() -> void`
- `test_every_map_has_two_vents_in_its_meadow() -> void`

## Private methods

`_settings`, `_layout`

## Uses

[BiomeCatalog](BiomeCatalog.md), [SurfaceLayout](SurfaceLayout.md), [TerrainSettings](TerrainSettings.md), [VentSpot](VentSpot.md)
