# test_cave_layout

`test/unit/test_cave_layout.gd` · extends `GutTest`

The underground world's plan (CaveLayout, user 2026-12-17): a closed shell round the hollow, caverns all joined by tunnels, sealed pockets for nests and dens, the first one just past the shell, and pockets claimed once each.

## Constants

`SIZE: int = 1024`, `HOLLOW: float = 60.0`

## Methods

- `test_the_same_seed_gives_the_same_plan() -> void`
- `test_nothing_is_carved_in_the_shell() -> void`
- `test_there_are_caverns_of_different_sizes_with_a_few_huge() -> void`
- `test_every_cavern_is_reachable_from_every_other() -> void`
- `test_pockets_are_sealed_and_enough_for_every_nest_and_den() -> void`
- `test_the_first_pocket_sits_just_past_the_shell() -> void`
- `test_the_first_nest_takes_the_first_pocket_and_pockets_are_used_once() -> void`
- `test_a_pocket_is_picked_in_the_asked_direction() -> void`
- `test_the_hollow_holds_an_ore_deposit() -> void`
- `test_every_pocket_has_an_ore_deposit_on_its_far_wall() -> void`
- `test_the_plan_packs_into_gpu_records() -> void`

## Private methods

`_settings`, `_layout`

## Uses

[CaveLayout](CaveLayout.md), [GpuWorld](GpuWorld.md), [TerrainSettings](TerrainSettings.md)
