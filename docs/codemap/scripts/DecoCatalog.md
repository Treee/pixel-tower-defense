# DecoCatalog

`game/data/deco_catalog.gd` · extends `RefCounted`

Floor decoration of the surface world (phase 2; DESIGN.md "Surface world, phase 2 as built"): looks only. Each pixel holds one byte in GpuWorld's deco image: the kind in bits 0-4, a variant in bits 5-7. The ids mirror DECO_* in deco.glslinc; the generator picks them by biome and world_render.glsl colors them.

## Constants

- `POCKET_GAS: int = 18`: Hidden things (phase 5): sealed gas pockets (variant = hint strength), their stains, den cracks (variant 4-7 glowing while the den sleeps).
- `VENT_GAS: int = 23`: Vents: fixed openings that leak their gas for good (variant 0 = throat, 1 = rim).
- `HINTS: Array[int]`: Hints at hidden things: placed by what they hint at, not by biome.
- `BY_BIOME: Array[Array]`: The kinds each biome's generator may stamp (BiomeCatalog ids; scorch comes from fire anywhere).

Also: `NONE: int = 0`, `FLOWER: int = 1`, `TUFT: int = 2`, `PEBBLE: int = 3`, `CLOVER: int = 4`, `LEAF: int = 5`, `ROOT: int = 6`, `MUSHROOM: int = 7`, `FERN: int = 8`, `CRACK: int = 9`, `RIPPLE: int = 10`, `BONE: int = 11`, `FROST: int = 12`, `DRIFT: int = 13`, `ASH: int = 14`, `CINDER: int = 15`, `EMBER: int = 16`, `SCORCH: int = 17`, `POCKET_POISON: int = 19`, `STAIN_GAS: int = 20`, `STAIN_POISON: int = 21`, `DEN_CRACK: int = 22`, `VENT_POISON: int = 24`, `NAMES: Array[String]`

## Methods

- `static kind_of(value: int) -> int`: The kind of a deco byte *value* (bits 0-4).
- `static variant_of(value: int) -> int`: The variant of a deco byte *value* (bits 5-7): a color, or a strength (scorch, heat).
- `static name_of(kind: int) -> String`: The name of kind *kind* ("" for NONE or an unknown id).

## Used by

[GpuWorld](GpuWorld.md)

## Tested by

[test_extractor_scenarios](test_extractor_scenarios.md), [test_pocket_scenarios](test_pocket_scenarios.md), [test_surface_scenarios](test_surface_scenarios.md)
