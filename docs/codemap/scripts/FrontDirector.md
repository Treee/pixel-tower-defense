# FrontDirector

`game/front_director.gd` · extends `Node`

Fronts (user, 2026-12-30, #80; DESIGN.md "Enemy flow"): the spots on the map's edge where the flow of enemies enters a surface run. A run has a set number of them, spread evenly round the edge from a direction rolled per run, and no new one opens by itself. Each front adds enemies (WaveDirector.extra_front_share) instead of splitting the flow.

Every front stands on ground with a way to the core: this node asks for the ground enemies' distance field (`flow_wanted`), takes the spot on the edge nearest each wanted direction (`read_flow()`), and GpuWorld puts an unseen structure there for the enemies to spawn around.

## Signals

- `flow_wanted`: Asks the world to read the distance field (GpuWorld.request_flow_read); read_flow() takes it.
- `front_requested(slot: int, at: Vector2)`: Asks the world to open front *slot* at *at* (world px).
- `fronts_found(fronts: Dictionary[int, Vector2])`: The fronts were found: slot -> position. Sent once a run.
- `sources_changed(fronts: Dictionary[int, float])`: The fronts enemies can come out of changed (slot -> direction from the core).

## Properties

- `@export_range(1, 8) front_count: int = 1`: Fronts in a run (user: one; research adds more, #82).
- `@export_range(1, 32) border_cells: int = 4`: How far from the map's border a front stands, in flow cells.
- `center: Vector2 = Vector2.ZERO`: The core, to turn positions into directions.

## Constants

- `MAX_SLOTS: int = 8`: Most fronts at once (they use the nests' slots, GpuWorld.NEST_SLOTS).
- `LOOK_FRAMES: int = 10`: Rendered frames between two reads of the field while no spot has turned up (they also run while the game is paused, as it is at the start).

## Methods

- `start(run_seed: int) -> void`: Starts a run: rolls the first front's direction and looks for the spots.
- `read_flow(dist: PackedFloat32Array, size: int, cell: float) -> void`: Takes the distance field (*dist*, *size*² cells of *cell* px): opens the fronts once the map's edge can be reached.
- `set_open(open: int) -> void`: Which structures have a path to the core (GpuWorld.structures_open; fronts are the first bits).
- `positions() -> Dictionary[int, Vector2]`: The fronts on the map: slot -> position.
- `sources() -> Dictionary[int, float]`: The fronts enemies can come out of: slot -> direction from the core. A front counts from the moment it is found (it was picked for its path), until the ground round it is closed off.
- `static wanted_angles(first: float, count: int) -> PackedFloat32Array`: *count* directions spread evenly round the core, from *first* on.
- `static find_spots(dist: PackedFloat32Array, size: int, wanted: PackedFloat32Array, border: int) -> Array[Vector2i]`: The cell for each of the *wanted* directions, on the *size*² distance field *dist*: the reached cell nearest that direction on the ring *border* cells inside the map's border. Without one there, rings farther in are tried, so a map whose edge is cut off still gets its fronts. Two fronts keep at least half their even spacing apart; one with no such spot is left out.

## Private methods

`_process`, `_ring`, `_roomy`

## In scenes and resources

- `game/main.tscn` node `FrontDirector` (Node)

## Uses

[GpuWorld](GpuWorld.md)

## Used by

[Main](Main.md)

## Tested by

[test_fronts](test_fronts.md), [test_surface_scenarios](test_surface_scenarios.md)
