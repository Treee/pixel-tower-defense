# StructureSites

`game/structure_sites.gd` · extends `RefCounted`

A map plan that knows where enemy structures (nests and dens) go: CaveLayout's sealed pockets or SurfaceLayout's clearings. GpuWorld asks `claim()` for each structure the directors request and writes it there.

## Methods

- `claim(_slot: int, _angle: float, _is_nest: bool) -> Vector2`: Takes a free spot for structure *slot* (a nest when *is_nest*, else a den) near *angle* (a direction from the core) and returns its center, or Vector2.INF when none is left. A spot is used once, so a lost structure's replacement goes elsewhere.

## Used by

[CaveLayout](CaveLayout.md), [GpuWorld](GpuWorld.md), [SurfaceLayout](SurfaceLayout.md)
