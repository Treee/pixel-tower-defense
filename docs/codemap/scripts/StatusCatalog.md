# StatusCatalog

`game/data/status_catalog.gd` · extends `RefCounted`

Statuses an enemy can carry (user, 2026-12-21; build order step 2). The GPU keeps a timer per status per enemy (`ST_*` in shaders/common.glslinc, same ids; effects in agents.glsl, sources in turrets.glsl). Shown on the enemy card and read by tests through ProbeResult.

## Constants

- `COLORS: Array[Color]`: Mirrored from ST_TINT in agents.glsl.

Also: `WET: int = 0`, `BURNING: int = 1`, `CHILLED: int = 2`, `FROZEN: int = 3`, `CORRODED: int = 4`, `POISONED: int = 5`, `NAMES: Array[String]`, `DESCRIPTIONS: Array[String]`

## Methods

- `static count() -> int`
- `static names_of(bits: int) -> PackedStringArray`: Names of the statuses set in *bits* (bit k = status k), in id order.

## Used by

[GpuWorld](GpuWorld.md), [WorldText](WorldText.md)

## Tested by

[test_horde_scenarios](test_horde_scenarios.md), [test_refinery_scenarios](test_refinery_scenarios.md), [test_status_scenarios](test_status_scenarios.md), [test_world_probe](test_world_probe.md)
