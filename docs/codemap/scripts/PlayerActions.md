# PlayerActions

`game/player_actions.gd` · extends `Node`

Everything a player can change in a run, with the player's rules: build, sell, move, walls, stone marks, upgrades, overdrive and supply order. The build controller (mouse and keys), the bot and scenario tests all act through here, so a test checks the same rules the player plays by (2026-12-16). Handles no input and draws nothing.

Every action that changes something emits `acted`, a readable log of the run.

## Signals

- `acted(action: StringName, details: Dictionary)`: An action changed the run: *action* names it (build, sell, move, wall, mark, upgrade, tech, overdrive, refinery_element), *details* says what and where.
- `wall_painted(cell: Vector2i)`: A wall pixel was bought at *cell* (main paints it into the world).
- `stone_marked(cells: Rect2i, on: bool)`: Stone in *cells* was marked for cutting (*on*) or unmarked.

## Properties

- `@export wall_cost: int = 1`: Rubble one wall pixel costs.
- `@export_range(0.0, 1.0) sell_refund: float = 1.0`: Share of a building's placement cost given back when it is sold.
- `undiscovered_black: bool = false`: Undiscovered ground is black (Main.set_undiscovered_black): refusals say nothing about it.

## Constants

- `VENT_SNAP: int = 4`: How far from a vent's middle, in px on each axis, an extractor still snaps onto it (see snap).

## Methods

- `setup(run_state: RunState, buildings: Buildings, world_size: int) -> void`: Hands down what the actions change: the run's wallet, the buildings and the world size.
- `set_lifetime(lifetime: LifetimeProgress) -> void`: Hands down the player's lifetime progress, for the tech tree (none in tests and tools).
- `set_visibility(data: PackedByteArray) -> void`: Takes the latest fog picture (see `GpuWorld.visibility_read`): buildings and walls may only go where it shows the ground in sight.
- `set_masks(masks: WorldMasks) -> void`: Hands down the world masks (main keeps them current from GpuWorld.masks_read): buildings may not stand on rock.
- `can_place(at: Vector2, kind: int = -1) -> bool`: Whether a building may stand at *at* (a cell center): spacing, core clearance, open ground and sight (user, 2026-12-28: build anywhere you can see). Costs and unlocks are checked by build. An extractor (*kind*) goes on a vent and nowhere else, every other kind anywhere but there.
- `can_move(slots: Array[int], offset: Vector2) -> bool`: Whether the buildings in *slots* may all move by *offset*.
- `refusal(at: Vector2, ignore: Array[int] = [], kind: int = -1) -> String`: Why a building (of *kind*) can't go at *at* ("" when it can), ignoring the buildings in *ignore* (the ones being moved). Agrees with can_place and can_move.
- `open_ground(at: Vector2, kind: int = -1) -> bool`: Open ground for a building's body: no rock or vent under it, seen or not (while no masks have arrived yet, ground in sight). For an extractor (*kind*): the middle of an open vent.
- `vent_gas(at: Vector2) -> int`: The gas (VentSpot.Gas) of the vent whose middle is at *at*, or VentSpot.NONE.
- `snap(at: Vector2, kind: int) -> Vector2`: Where a *kind* aimed at *at* would go: an extractor snaps onto a vent in sight within VENT_SNAP px, everything else stays put.
- `is_visible(at: Vector2) -> bool`: True when the ground at *at* is in sight (always true without fog data).
- `is_hidden(at: Vector2) -> bool`: True when *at* was never in sight and undiscovered ground is black: the UI may say nothing about it (#50). The masks are up to a second old, so it can lag that much behind.
- `refund_of(slot: int) -> int`: Rubble selling *slot* would give back now.
- `build(at: Vector2, kind: int) -> int`: Buys a *kind* blueprint at *at* (snapped to its cell's center) if the kind is unlocked, the spot allows it and the rubble is there. Returns its slot, or BuildingLayout.NO_BUILDING.
- `sell(slots: Array[int]) -> int`: Sells the buildings in *slots*; returns the rubble given back.
- `move(slots: Array[int], offset: Vector2) -> bool`: Moves the buildings in *slots* by *offset* if they may all go there (moves are free); returns whether they moved.
- `paint_wall(cell: Vector2i) -> bool`: Buys a wall pixel at *cell* if it is in sight, not on a vent, and the rubble is there.
- `mark_stone(cells: Rect2i, on: bool) -> void`: Marks the stone in *cells* for cutting (*on*) or clears the marks.
- `buy_upgrade(track: int) -> bool`: Buys the next level of upgrade *track* if possible; returns whether it did.
- `buy_tech(track: TechCatalog.Track) -> bool`: Buys the next level of tech *track* with tech points if possible; returns whether it did.
- `toggle_overdrive() -> void`
- `set_refinery_element(slot: int, element: int) -> void`: Sets the element the refinery in *slot* makes (one of ElementCatalog.AMMO).

## In scenes and resources

- `game/main.tscn` node `PlayerActions` (Node)

## Uses

[BuildingCatalog](BuildingCatalog.md), [BuildingLayout](BuildingLayout.md), [Buildings](Buildings.md), [LifetimeProgress](LifetimeProgress.md), [ResourceCatalog](ResourceCatalog.md), [RunState](RunState.md), [TechCatalog](TechCatalog.md), [VentSpot](VentSpot.md), [WorldMasks](WorldMasks.md)

## Used by

[BotPlayer](BotPlayer.md), [BuildController](BuildController.md), [Main](Main.md)

## Tested by

[ScenarioTest](ScenarioTest.md), [test_bot](test_bot.md), [test_extractor](test_extractor.md), [test_inspector](test_inspector.md), [test_phase5](test_phase5.md)
