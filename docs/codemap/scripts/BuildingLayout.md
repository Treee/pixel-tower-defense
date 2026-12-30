# BuildingLayout

`game/building_layout.gd` · extends `RefCounted`

The player's buildings as numbered slots: position, kind and build progress per slot. Slots match the GPU turret buffer, so a removed building leaves a free slot that the next placement reuses. A building starts as a blueprint and is built once it has received its cost in build power. Pure data and rules (spacing, core clearance), no nodes, so it can be unit tested.

## Properties

- `spacing: float = 6.0`: Minimum distance between building centers on either axis, in world pixels: BODY + 1 leaves a 1 px gap, so bodies never touch but builds can be packed tight.
- `center: Vector2 = Vector2.ZERO`
- `core_clearance: float = 0.0`: Buildings must stay at least this far from the center (keeps the core clear).
- `freed: int = 0`: Counts removes and moves: whenever it changes, ground may have come free (the bot forgets the spots it found no room in).
- `max_slots: int = 0`: Most slots there can be (the GPU world's building buffer size); 0 = no limit. Once every slot is taken, `add()` refuses and `can_place()` says no.

## Constants

- `BODY: int = 5`: Side of every building's square body, in world pixels.
- `BUCKET: float = 8.0`: Spatial grid (2026-12-15): bucket -> slots whose center lies in it, so spacing and hit checks look only at nearby buildings instead of all of them (the bot checks thousands of spots a decision; scanning every building each time cost it 50-65 ms late in a run).

Also: `NO_BUILDING: int = -1`

## Methods

- `_init(layout_center: Vector2 = Vector2.ZERO, clearance: float = 0.0) -> void`
- `add(at: Vector2, kind: int, cost: int = 0) -> int`: Adds a blueprint that needs *cost* build power and returns its slot (the last freed slot if there is one). A cost of 0 makes it built at once. Returns `NO_BUILDING` when every slot is taken (see `max_slots`).
- `is_full() -> bool`: True when every slot up to `max_slots` is in use, so no new building fits anywhere.
- `remove(slot: int) -> void`
- `move(slot: int, at: Vector2) -> void`
- `enable_mask(world_size: int) -> void`: Keeps a spacing mask for a *world_size* map (see _crowd), stamped from the buildings already standing.
- `has(slot: int) -> bool`
- `position_of(slot: int) -> Vector2`
- `kind_of(slot: int) -> int`
- `is_built(slot: int) -> bool`
- `progress_of(slot: int) -> int`: Build power received so far.
- `cost_of(slot: int) -> int`
- `remaining(slot: int) -> int`: Build power still missing.
- `add_progress(slot: int, amount: int) -> bool`: Delivers *amount* build power; returns true when this finished the building.
- `ruin(slot: int) -> void`: Turns a built building back into a blueprint with no progress (destroyed: a ruin that is rebuilt like any blueprint). Keeps its slot, position and kind.
- `count() -> int`: How many buildings stand, blueprints and ruins included.
- `count_of(kind: int) -> int`: How many buildings of *kind* stand, blueprints and ruins included.
- `built_count_of(kind: int) -> int`: How many buildings of *kind* are built.
- `slots() -> Array[int]`: All slots in use, lowest first. Builds the whole list (slow with 100k buildings): in code that runs often use `count()`, `built_count_of()`, `slots_in_rect()` or a walk up to `slot_end()`.
- `slot_end() -> int`: One past the highest slot ever used: every slot lies below it (freed ones included, see has), for walking all slots without building a list.
- `slot_at(at: Vector2) -> int`: The slot whose body covers *at*, or NO_BUILDING.
- `slots_in_rect(rect: Rect2) -> Array[int]`: The slots whose centers lie in *rect*, lowest first. Looks only at the buckets the rect covers (a scan of every slot when the rect spans more buckets than there are buildings).
- `can_place(at: Vector2, ignore: Array[int] = []) -> bool`: Whether a building fits at *at*: clear of the core and `spacing` away from every building except those in *ignore* (the ones moving), with a slot free for a new one (moving needs none).
- `can_move(group: Array[int], offset: Vector2) -> bool`: Whether every slot in *group* can move by *offset* (they may not land on each other either, but they keep their spacing since they move together).

## Private methods

`_stamp`, `_bucket_of`, `_bucket_add`, `_bucket_remove`, `_near`

## Used by

[BotPlayer](BotPlayer.md), [BuildController](BuildController.md), [BuildingInfo](BuildingInfo.md), [Buildings](Buildings.md), [CursorTooltip](CursorTooltip.md), [ExceptionOverlay](ExceptionOverlay.md), [FirepowerLayer](FirepowerLayer.md), [Network](Network.md), [PlayerActions](PlayerActions.md), [PowerLayer](PowerLayer.md), [ScaleBase](ScaleBase.md), [unit_scale](unit_scale.md), [WorldMasks](WorldMasks.md)

## Tested by

[bench_bot_scenarios](bench_bot_scenarios.md), [bench_overlay_scenarios](bench_overlay_scenarios.md), [bench_scale_scenarios](bench_scale_scenarios.md), [ScenarioTest](ScenarioTest.md), [test_beam_scenarios](test_beam_scenarios.md), [test_boss_scenarios](test_boss_scenarios.md), [test_bot](test_bot.md), [test_building_layout](test_building_layout.md), [test_building_scenarios](test_building_scenarios.md), [test_canopy_scenarios](test_canopy_scenarios.md), [test_chip_scenarios](test_chip_scenarios.md), [test_combat_scenarios](test_combat_scenarios.md), [test_dig_scenarios](test_dig_scenarios.md), [test_extractor_scenarios](test_extractor_scenarios.md), [test_grove_scenarios](test_grove_scenarios.md), [test_hardness_scenarios](test_hardness_scenarios.md), [test_horde_digger_scenarios](test_horde_digger_scenarios.md), [test_horde_element_scenarios](test_horde_element_scenarios.md), [test_horde_flyer_scenarios](test_horde_flyer_scenarios.md), [test_horde_scenarios](test_horde_scenarios.md), [test_material_scenarios](test_material_scenarios.md), [test_network](test_network.md), [test_overlay_scenarios](test_overlay_scenarios.md), [test_perf_scenarios](test_perf_scenarios.md), [test_pickup_scenarios](test_pickup_scenarios.md), [test_pocket_scenarios](test_pocket_scenarios.md), [test_power_scenarios](test_power_scenarios.md), [test_refinery](test_refinery.md), [test_refinery_scenarios](test_refinery_scenarios.md), [test_status_scenarios](test_status_scenarios.md), [test_supply](test_supply.md), [test_surface_scenarios](test_surface_scenarios.md), [test_target_scenarios](test_target_scenarios.md), [test_terrain_scenarios](test_terrain_scenarios.md), [test_undiscovered_scenarios](test_undiscovered_scenarios.md)
