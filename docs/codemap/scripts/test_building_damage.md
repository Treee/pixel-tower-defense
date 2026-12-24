# test_building_damage

`test/unit/test_building_damage.gd` · extends `GutTest`

Enemies wearing buildings down: repairs by build power, wrecked buildings becoming ruins that charge their placement rubble again and keep their XP.

## Constants

`AT: Vector2 = Vector2(76, 64)`

## Methods

- `before_each() -> void`
- `test_a_relay_in_reach_repairs_a_damaged_building() -> void`
- `test_a_damaged_transmitter_heals() -> void`
- `test_a_wrecked_building_becomes_a_ruin_and_pays_again() -> void`
- `test_a_rebuilt_ruin_keeps_its_xp() -> void`
- `test_an_unpaid_ruin_waits_for_rubble() -> void`
- `test_bigger_and_later_enemies_bite_harder() -> void`
- `test_the_gpu_variant_carries_its_element_and_waves_scale_hazards() -> void`
- `test_an_emp_turns_off_a_transmitters_reach_until_it_wears_off() -> void`
- `test_a_dark_generator_stops_sending() -> void`
- `test_a_wrecked_transmitter_cuts_off_what_only_it_reached_and_its_rebuild_restores_it() -> void`

## Private methods

`_built_gun`, `_waits_for_power`, `_levels`, `_built`, `_dark`

## Uses

[BuildingCatalog](BuildingCatalog.md), [Buildings](Buildings.md), [ElementCatalog](ElementCatalog.md), [EnemyCatalog](EnemyCatalog.md), [EnemyVariant](EnemyVariant.md), [GpuWorld](GpuWorld.md), [ResourceCatalog](ResourceCatalog.md), [RunState](RunState.md)
