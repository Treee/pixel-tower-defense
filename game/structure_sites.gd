class_name StructureSites
extends RefCounted
## A map plan that knows where enemy structures (nests and dens) go: CaveLayout's sealed
## pockets or SurfaceLayout's clearings. GpuWorld asks [method claim] for each structure the
## directors request and writes it there.


## Takes a free spot for structure [param slot] (a nest when [param is_nest], else a den) near
## [param angle] (a direction from the core) and returns its center, or Vector2.INF when none is
## left. A spot is used once, so a lost structure's replacement goes elsewhere.
func claim(_slot: int, _angle: float, _is_nest: bool) -> Vector2:
	return Vector2.INF
