class_name RoutesLayer
extends OverlayLayer
## Enemy routes (DESIGN.md "Overlays"): the way ground enemies walk from each nest and den to the
## core, traced down the flow field the way they steer (to the cheapest of the 8 neighboring
## cells, no corner cutting past a blocked one). Brighter where more burrows' routes share a
## path; chevrons along it point toward the core. Shows the true field only: big waves split
## over the alternate routes too, and diggers and flyers follow fields of their own.

## A route's color, from one burrow (low) to MANY or more sharing the path (high).
const MANY: int = 4
const LOW: Color = Color(1.0, 0.7, 0.25, 0.55)
const HIGH: Color = Color(1.0, 0.2, 0.15, 0.9)
## The soft edge round a route, so it still shows on the minimap.
const HALO_ALPHA: float = 0.35
## Cells between two chevrons along a route.
const CHEVRON_EVERY: int = 10
## Longest route traced, in cells (the world's flow grid is 256 on a side).
const MAX_STEPS: int = 4096

var _world: GpuWorld
var _size: int = 0
var _dist: PackedFloat32Array = PackedFloat32Array()
var _fresh: bool = false
## Burrows' routes per flow cell (row by row), from the last trace, for the tooltip.
var counts: PackedByteArray = PackedByteArray()
## Nests and dens per flow cell, as [nests, dens] for cells on a route.
var _sources_at: Dictionary[int, Vector2i] = {}
## Each route as flow cells from its burrow to the core, for the chevrons.
var _paths: Array[PackedInt32Array] = []


func _init(world: GpuWorld = null) -> void:
	id = &"routes"
	title = "Enemy routes"
	hint = "The way ground enemies walk from each nest and den to the core. Brighter where routes meet."
	refresh_seconds = 2.0
	_world = world
	if world != null:
		cell = world.cell_px
		world.flow_read.connect(_on_flow_read)
	ramp = Gradient.new()
	ramp.set_color(0, LOW)
	ramp.set_color(1, HIGH)
	legend_low = "1 burrow"
	legend_high = "%d+" % MANY


func shown(on: bool) -> void:
	if on and _world != null:
		_world.request_flow_read()


func field() -> Image:
	if _world == null:
		return null
	_world.request_flow_read() # For the next refresh: buildings and digging move the routes.
	if not _fresh:
		return null
	_fresh = false
	_trace(_world.structure_positions)
	return to_image(counts, _size)


func _on_flow_read(dist: PackedFloat32Array) -> void:
	_dist = dist
	_size = _world.flow_size()
	_fresh = dist.size() == _size * _size


func _trace(burrows: Dictionary[int, Vector2]) -> void:
	counts = PackedByteArray()
	counts.resize(_size * _size)
	_sources_at.clear()
	_paths.clear()
	var c: float = maxf(cell, 1.0)
	for slot: int in burrows:
		var at: Vector2 = burrows[slot]
		var start: Vector2i = Vector2i(floori(at.x / c), floori(at.y / c))
		var path: PackedInt32Array = trace_route(_dist, _size, start)
		if path.size() < 2:
			continue
		_paths.append(path)
		var den: bool = slot >= GpuWorld.NEST_SLOTS
		for index: int in path:
			counts[index] = mini(counts[index] + 1, 255)
			var had: Vector2i = _sources_at.get(index, Vector2i.ZERO)
			_sources_at[index] = had + (Vector2i(0, 1) if den else Vector2i(1, 0))


func value_at(at: Vector2) -> String:
	if _size == 0:
		return ""
	# The cell under the cursor or, on a route's soft edge, the busiest route next to it.
	var c: float = maxf(cell, 1.0)
	var best: Vector2i = Vector2i.ZERO
	for dy: int in range(-1, 2):
		for dx: int in range(-1, 2):
			var index: int = OverlayLayer.cell_index(at + Vector2(dx, dy) * c, c, _size)
			var here: Vector2i = _sources_at.get(index, Vector2i.ZERO)
			if here.x + here.y > best.x + best.y:
				best = here
	return "" if best == Vector2i.ZERO else route_text(best)


## The tooltip line for a cell on the routes of [param sources].x nests and .y dens.
static func route_text(sources: Vector2i) -> String:
	var parts: PackedStringArray = PackedStringArray()
	if sources.x > 0:
		parts.append("%d nest%s" % [sources.x, "" if sources.x == 1 else "s"])
	if sources.y > 0:
		parts.append("%d den%s" % [sources.y, "" if sources.y == 1 else "s"])
	return "Enemy route from %s" % " and ".join(parts)


func draw_marks(canvas: CanvasItem) -> void:
	var c: float = maxf(cell, 1.0)
	for path: PackedInt32Array in _paths:
		for i: int in range(floori(CHEVRON_EVERY * 0.5), path.size() - 1, CHEVRON_EVERY):
			var here: Vector2 = _middle(path[i], c)
			var there: Vector2 = _middle(path[mini(i + 2, path.size() - 1)], c)
			if there == here:
				continue
			var dir: Vector2 = (there - here).normalized()
			var side: Vector2 = dir.orthogonal() * c * 0.6
			var tip: Vector2 = here + dir * c * 0.6
			var back: Vector2 = here - dir * c * 0.4
			canvas.draw_polyline(PackedVector2Array([back + side, tip, back - side]), HIGH, 1.0)


func _middle(index: int, c: float) -> Vector2:
	return (Vector2(index % _size, floori(index / float(_size))) + Vector2(0.5, 0.5)) * c


## The cells (index y * size + x) ground enemies walk from [param start] to the core down the
## distance field [param dist] ([param size]² cells): each step to the cheapest of the 8
## neighbors, not cutting a corner past a blocked cell, as agents.glsl steers. Ends where no
## neighbor is cheaper (the core, or a dead end); empty when [param start] is off the grid or
## no path leads from it.
static func trace_route(dist: PackedFloat32Array, size: int, start: Vector2i) -> PackedInt32Array:
	var path: PackedInt32Array = PackedInt32Array()
	if start.x < 0 or start.y < 0 or start.x >= size or start.y >= size:
		return path
	var blocked: float = GpuWorld.INF_DIST * 0.5
	var here: Vector2i = start
	var best: float = dist[here.y * size + here.x]
	if best >= blocked:
		# A burrow sits in rock it opens itself: start from its cheapest open neighbor.
		var out: Vector2i = _cheapest_neighbor(dist, size, here, best, false)
		if out == here:
			return path
		here = out
		best = dist[here.y * size + here.x]
	path.append(here.y * size + here.x)
	for step: int in MAX_STEPS:
		var next: Vector2i = _cheapest_neighbor(dist, size, here, best, true)
		if next == here:
			break
		here = next
		best = dist[here.y * size + here.x]
		path.append(here.y * size + here.x)
	return path


static func _cheapest_neighbor(dist: PackedFloat32Array, size: int, at: Vector2i, best: float,
		no_corners: bool) -> Vector2i:
	var blocked: float = GpuWorld.INF_DIST * 0.5
	var pick: Vector2i = at
	for dy: int in range(-1, 2):
		for dx: int in range(-1, 2):
			var to: Vector2i = at + Vector2i(dx, dy)
			if (dx == 0 and dy == 0) or not _inside(to, size):
				continue
			if no_corners and dx != 0 and dy != 0 and (_at(dist, size, at + Vector2i(dx, 0)) >= blocked
					or _at(dist, size, at + Vector2i(0, dy)) >= blocked):
				continue
			var d: float = dist[to.y * size + to.x]
			if d < best:
				best = d
				pick = to
	return pick


static func _inside(at: Vector2i, size: int) -> bool:
	return at.x >= 0 and at.y >= 0 and at.x < size and at.y < size


static func _at(dist: PackedFloat32Array, size: int, at: Vector2i) -> float:
	return dist[at.y * size + at.x] if _inside(at, size) else GpuWorld.INF_DIST


## Routes per cell as a picture: a route cell in the ramp's color for how many share it, with a
## soft edge on the cells round it.
static func to_image(route_counts: PackedByteArray, size: int) -> Image:
	var image: Image = Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	for index: int in route_counts.size():
		var count: int = route_counts[index]
		if count == 0:
			continue
		var color: Color = LOW.lerp(HIGH, clampf((count - 1) / float(MANY - 1), 0.0, 1.0))
		var x: int = index % size
		var y: int = floori(index / float(size))
		var halo: Color = Color(color, color.a * HALO_ALPHA)
		for dy: int in range(-1, 2):
			for dx: int in range(-1, 2):
				var hx: int = x + dx
				var hy: int = y + dy
				if hx < 0 or hy < 0 or hx >= size or hy >= size or route_counts[hy * size + hx] != 0:
					continue
				if image.get_pixel(hx, hy).a < halo.a:
					image.set_pixel(hx, hy, halo)
		image.set_pixel(x, y, color)
	return image
