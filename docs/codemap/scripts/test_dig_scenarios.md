# test_dig_scenarios

`test/scenarios/test_dig_scenarios.gd` · extends [ScenarioTest](ScenarioTest.md)

Turrets dig the rock the player marks, and transmitters pick up what it drops (user, 2026-12-18: "turrets breaking rock should be the only source of rubble and ore with transmitters picking up what is near").

## Constants

- `BLOCK_AT: Vector2 = Vector2(30.0, 0.0)`: A block of stone east of the core, half of it marked: a gun between it and the core.
- `LOW: float = 4.0`: Digging uphill (user, 2026-12-28, #33): a turret digs marked rock on its own terrace and one terrace (TerrainSettings.TIER_LEVELS) up, whatever its sight line says; higher rock is too high. The turret's ground, in levels: the bottom of tier 1.
- `RISE_AT: float = 25.0`: The ground rises here (px east of the core), between the turret and the block.

Also: `BLOCK_HALF: int = 4`, `GUN_AT: Vector2 = Vector2(14.0, 0.0)`

## Methods

- `test_a_gun_digs_only_the_marked_half() -> void`
- `test_the_drill_digs() -> void`
- `test_the_charge_digs() -> void`
- `test_the_emitter_digs() -> void`
- `test_the_sprayer_digs_a_little() -> void`
- `test_a_drill_pierces_unmarked_rock_but_only_so_far() -> void`: Railgun penetration (user, 2026-12-18), kept by the Drill: a beam pierces rock by its damage, fading with distance and getting dearer with every pixel bored, so one pulse only goes a little way. Wear stays in the rock, so pulse after pulse the tunnel grows, but never past the beam's full length (18 px since 2026-12-23; was 16). Here a Drill holds a tough enemy standing in front of an unmarked wall 10-33 px away: the beam runs on into the wall.
- `test_a_transmitter_picks_up_rubble_and_ships_it_to_the_core() -> void`
- `test_every_turret_digs_through_ground_rising_one_terrace() -> void`
- `test_no_turret_digs_two_terraces_up() -> void`
- `test_marked_rock_out_of_reach_says_it_is_too_high() -> void`

## Private methods

`_paint_block`, `_count`, `_dug_by`, `_raise_ground`, `_dug_uphill_by`, `_hover_block`

## Uses

[BuildingCatalog](BuildingCatalog.md), [BuildingLayout](BuildingLayout.md), [EnemyCatalog](EnemyCatalog.md), [PixelMaterial](PixelMaterial.md), [ProbeResult](ProbeResult.md), [ScenarioTest](ScenarioTest.md), [TerrainSettings](TerrainSettings.md)
