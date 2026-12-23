# test_target_scenarios

`test/scenarios/test_target_scenarios.gd` · extends [ScenarioTest](ScenarioTest.md)

Still targets (2026-12-16): enemies that never move (EnemyVariant.still), placed exactly, so a test controls who stands where: a line for the Drill's beam, a ring round a fire enemy for its burning ground, an acid enemy against a gun. One enemy's HP per tick is read through the world probe (follow_enemy), so damage per hit is measured, not guessed from kill counts.

## Constants

- `LINE: Array[Vector2]`: A line straight east of the turret, 4 px apart: in the gun's reach (23).
- `DRILL_LINE: Array[Vector2]`: A line in the Drill's shorter reach (18): 5-14 px from it, 3 px apart.
- `FIRE_SPOT: Vector2 = Vector2(40, 0)`: A fire multipixel just inside the gun's reach (20 px), with neighbors just outside it (over 23 px) but inside its burning ground (radius 5 for a 2 px body). The burning ground fills about 85% of its disk, so a neighbor or two may stand on a cell that didn't catch. (2026-12-23: 3 px farther out, with the gun's reach 20 -> 23.)
- `ROCK_CENTER: Vector2 = Vector2(36, 0)`: A stone disk behind a Drill target at DRILL_LINE[0], on the beam's row (offsets 33-39: 13-19 px from the Drill; its beam fades to nothing at 18 px; 2 px farther out since 2026-12-23, with the reach 16 -> 18).

Also: `TURRET_SPOT: Vector2 = Vector2(20, 0)`, `NEIGHBOR_SPOTS: Array[Vector2]`, `ROCK_RADIUS: int = 3`

## Methods

- `test_a_drill_beam_pierces_a_whole_line() -> void`
- `test_a_drill_ramps_up_on_one_target() -> void`
- `test_a_drill_beam_bores_into_rock_only_within_its_reach() -> void`
- `test_a_gun_kills_a_line_one_by_one() -> void`
- `test_drill_hits_follow_element_resists() -> void`
- `test_frost_resists_gun_hits() -> void`
- `test_a_frost_enemy_close_by_chills_the_gun() -> void`
- `test_a_plain_death_leaves_the_gun_alone() -> void`
- `test_a_fire_death_burns_the_gun() -> void`
- `test_an_acid_death_corrodes_the_gun() -> void`
- `test_an_electric_death_darkens_the_gun() -> void`
- `test_burning_ground_kills_enemies_standing_in_it() -> void`
- `test_a_sprayer_wets_the_ground_and_the_water_dries() -> void`

## Private methods

`_armed`, `_line_fight`, `_name`, `_hits_on`, `_dies_against_the_gun`, `_burning_ground`, `_water_near`

## Uses

[BuildingCatalog](BuildingCatalog.md), [BuildingLayout](BuildingLayout.md), [ElementCatalog](ElementCatalog.md), [EnemyCatalog](EnemyCatalog.md), [PixelMaterial](PixelMaterial.md), [ScenarioTest](ScenarioTest.md)
