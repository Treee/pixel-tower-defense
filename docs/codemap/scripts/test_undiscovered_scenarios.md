# test_undiscovered_scenarios

`test/scenarios/test_undiscovered_scenarios.gd` · extends [ScenarioTest](ScenarioTest.md)

Undiscovered ground that is black (#50): the UI says nothing about ground never seen, ground seen before stays known, and with the setting off everything is told as usual.

## Constants

- `FAR: Vector2 = Vector2(76.0, 0.0)`: Out of the core's sight, inside the arena.

Also: `CORE_SIGHT: float = 40.0`

## Methods

- `test_black_ground_gives_nothing_away_until_seen() -> void`
- `test_known_map_tells_as_before() -> void`

## Private methods

`_spot`, `_look`, `_start_with_far_vent`

## Uses

[BuildingCatalog](BuildingCatalog.md), [BuildingLayout](BuildingLayout.md), [GpuWorld](GpuWorld.md), [Main](Main.md), [ProbeResult](ProbeResult.md), [ResourceCatalog](ResourceCatalog.md), [ScenarioTest](ScenarioTest.md), [VentSpot](VentSpot.md), [WorldText](WorldText.md)
