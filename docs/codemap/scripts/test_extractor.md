# test_extractor

`test/unit/test_extractor.gd` · extends `GutTest`

Extractors (user, 2026-12-28; #45): they stand on a vent's middle and nowhere else, snap onto a vent near the mouse, and turn its gas into rubble at each gas's own rate, straight to the core.

## Constants

`CORE_AT: Vector2 = Vector2(64, 64)`, `WORLD: int = 128`, `EXPLOSIVE_AT: Vector2 = Vector2(90.5, 64.5)`, `POISON_AT: Vector2 = Vector2(64.5, 90.5)`

## Methods

- `before_each() -> void`
- `test_only_goes_on_a_vent() -> void`
- `test_snaps_onto_a_vent_in_reach() -> void`
- `test_fog_hides_vents() -> void`
- `test_each_gas_pays_its_own_rate() -> void`
- `test_a_blueprint_a_dark_one_and_a_ruin_pay_nothing() -> void`
- `test_moves_only_to_another_vent() -> void`
- `test_the_inspector_shows_what_it_makes() -> void`
- `test_black_ground_hides_what_was_never_seen() -> void`

## Private methods

`_put_vent`, `_extractor`, `_income`

## Uses

[BuildingCatalog](BuildingCatalog.md), [BuildingInfo](BuildingInfo.md), [Buildings](Buildings.md), [InspectorText](InspectorText.md), [PlayerActions](PlayerActions.md), [ResourceCatalog](ResourceCatalog.md), [RunState](RunState.md), [WorldMasks](WorldMasks.md)
