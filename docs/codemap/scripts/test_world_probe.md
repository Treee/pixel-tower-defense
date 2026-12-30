# test_world_probe

`test/unit/test_world_probe.gd` · extends `GutTest`

The world probe's result (ground and enemies under the cursor) and the words shown for it: ground, debris piles, enemies, dens.

## Methods

- `test_a_pile_under_the_cursor_reads_its_units() -> void`
- `test_ground_out_of_sight_and_unexplored() -> void`
- `test_rock_names_its_hardness_and_hit_points() -> void`
- `test_marked_rock_above_every_turret_says_so() -> void`
- `test_a_hovered_enemy_decodes_with_its_variant_slot() -> void`
- `test_statuses_decode_for_hovered_and_followed_enemies() -> void`
- `test_enemy_text_names_its_statuses() -> void`
- `test_enemy_text_names_it_and_what_hurts_it() -> void`
- `test_a_horde_stack_decodes_with_its_count_wound_and_ground() -> void`
- `test_stack_text_counts_the_stack() -> void`
- `test_swarm_goes_to_the_horde_plain_or_with_an_element() -> void`
- `test_element_kinds_hold_fewer_per_pixel_and_carry_their_color() -> void`
- `test_kinds_spawn_in_their_layer() -> void`
- `test_spawn_rings_widen_for_big_batches() -> void`
- `test_rings_of_two_kinds_at_one_spot_become_bands() -> void`
- `test_damage_taken_lists_only_what_differs() -> void`
- `test_den_text_by_state() -> void`
- `test_dens_are_found_by_position_and_know_their_horde() -> void`
- `test_black_ground_names_only_what_was_seen() -> void`

## Private methods

`_probe_bytes`

## Uses

[BuildingInfo](BuildingInfo.md), [DenDirector](DenDirector.md), [ElementCatalog](ElementCatalog.md), [EnemyCatalog](EnemyCatalog.md), [EnemyVariant](EnemyVariant.md), [GpuWorld](GpuWorld.md), [HordeLayer](HordeLayer.md), [PixelMaterial](PixelMaterial.md), [ProbeResult](ProbeResult.md), [StatusCatalog](StatusCatalog.md), [WorldText](WorldText.md)
