# ProbeResult

`prototype/perf/probe_result.gd` · extends `RefCounted`

What the world probe (shaders/probe.glsl) found under the cursor: the world cell there and the nearest visible enemy, plus the enemy being followed (a clicked enemy card). Decoded from the probe's result words; GpuWorld emits one with probe_read. Also the nearest visible pixel horde stack.

## Properties

- `at: Vector2 = Vector2.ZERO`: Where the probe looked, in world pixels.
- `material: int = PixelMaterial.EMPTY`: The world cell there: material id and its life byte (a debris pile's units).
- `life: int = 0`
- `hardness: int = PixelMaterial.HARD_STONE`: Stone's hardness (PixelMaterial.HARD_*); HARD_STONE for anything else.
- `visibility: int = 0`
- `too_high: bool = false`: Marked rock in range of a turret, but on ground too high for every turret in range to dig.
- `hovered: Enemy`: The nearest visible enemy to the point, or null.
- `stack: Stack`: The nearest visible horde stack to the point, or null.
- `followed: Enemy`: The followed enemy as it is now (null when nothing is followed).
- `follow_asked: int = -1`: The agent index this probe was asked to follow (-1 = none). A result already on its way when the player clicked an enemy was asked for nothing: it says nothing about that enemy.

## Constants

- `VIS_SEEN: int = 1`: Visibility bits of a cell (fog_sight.glsl): seen now, seen at some point.
- `VIS_REMEMBERED: int = 4`: Seen at some point, by the fog's memory (VIS_REMEMBERED in probe.glsl).
- `WORDS: int = 28`: Result layout, in 4-byte words (probe.glsl).

Also: `VIS_EXPLORED: int = 2`, `HOVERED_AT: int = 3`, `FOLLOWED_AT: int = 13`, `STACK_AT: int = 23`, `TOO_HIGH_AT: int = 27`

## Methods

- `static decode(data: PackedByteArray, probe_at: Vector2) -> ProbeResult`: Decodes *data* (the probe buffer) for a probe at *probe_at*.
- `is_seen() -> bool`: Whether the cell is in sight now (fog hides what is under it otherwise).
- `is_explored() -> bool`: Whether the cell was ever seen (its material is known, as last seen).
- `is_discovered() -> bool`: Whether the player ever had the cell in sight, now or before. False is ground that undiscovered black hides (#50).
- `pile_units() -> int`: Units in a debris pile here (rubble or ore bits; a pile's life byte, at least 1).

## Private methods

`_stack`, `_enemy`

## class Enemy

One enemy as the agents buffer holds it.

### Properties

- `index: int = -1`
- `position: Vector2 = Vector2.ZERO`
- `hp: float = 0.0`
- `kind: int = 0`
- `agent_seed: int = 0`
- `variant_slot: int = 0`: Its slot in the variant table (GpuWorld.variant_in_slot gives what it is).
- `statuses: int = 0`: Its statuses now: bit k = StatusCatalog id k.

### Methods

- `has_status(status: int) -> bool`
- `is_alive() -> bool`

## class Stack

A pixel horde stack: how many enemies of which horde kind stand on one pixel.

### Properties

- `pixel: Vector2i = Vector2i.ZERO`
- `count: int = 0`
- `kind: int = 0`: HordeLayer kind (GpuWorld.horde_kind_variant gives what it is).
- `wound: float = 0.0`: The top enemy's damage taken, as a share of its HP (0 to 1).
- `statuses: int = 0`: Its ground's statuses: bit k = StatusCatalog id k.

## Uses

[HordeLayer](HordeLayer.md), [PixelMaterial](PixelMaterial.md)

## Used by

[GpuWorld](GpuWorld.md), [Main](Main.md), [WorldText](WorldText.md)

## Tested by

[ScenarioTest](ScenarioTest.md), [test_dig_scenarios](test_dig_scenarios.md), [test_undiscovered_scenarios](test_undiscovered_scenarios.md), [test_world_probe](test_world_probe.md)
