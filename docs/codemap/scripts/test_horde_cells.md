# test_horde_cells

`test/unit/test_horde_cells.gd` · extends `GutTest`

The pixel horde's cell maths on the CPU side (HordeLayer mirrors horde_common.glslinc and take_damage in horde.glsl): packing a stack, and damage turning into kills with the top enemy's wound carrying over.

## Methods

- `test_a_stack_packs_and_unpacks() -> void`
- `test_a_small_hit_only_wounds_the_top_enemy() -> void`
- `test_wounds_add_up_to_a_kill() -> void`
- `test_one_big_hit_kills_several_and_overkill_carries_on() -> void`
- `test_damage_past_the_stack_empties_it() -> void`
- `test_no_damage_changes_nothing() -> void`
- `test_a_kind_record_holds_the_variant_numbers() -> void`
- `test_the_horde_shaders_compile() -> void`

## Shaders

`prototype/perf/shaders/bullets.glsl`, `prototype/perf/shaders/horde.glsl`, `prototype/perf/shaders/turrets.glsl`

## Uses

[EnemyCatalog](EnemyCatalog.md), [EnemyVariant](EnemyVariant.md), [HordeLayer](HordeLayer.md)
