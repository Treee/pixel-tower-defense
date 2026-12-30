class_name RoutesLayer
extends OverlayLayer
## Enemy routes (DESIGN.md "Overlays"): the way ground enemies walk from each nest and den to the
## core, traced down the flow field the way they steer (to the cheapest of the 8 neighboring
## cells, no corner cutting past a blocked one). Redder where more burrows' routes share a
## path; chevrons along it point toward the core. Shows the true field only: big waves split
## over the alternate routes too, and diggers and flyers follow fields of their own.
## Traced and painted on a worker thread (about 20 ms on the full map) once the flow field is read.

## Burrows sharing a path that reach the ramp's last color.
const MANY: int = 4
## The soft edge round a route, so it still shows on the minimap.
const HALO_ALPHA: float = 0.35
## Cells between two chevrons along a route.
const CHEVRON_EVERY: int = 10
## Longest route traced, in cells (the full map's flow grid is 512 on a side).
const MAX_STEPS: int = 4096

var _world: GpuWorld
var _size: int = 0
## A refresh asked for the flow field: trace it when it arrives.
var _asked: bool = false
## Burrows' routes per flow cell (row by row), from the last trace, for the tooltip.
var counts: PackedByteArray = PackedByteArray()
## Nests and dens per flow cell, as [nests, dens] for cells on a route.
var _sources_at: Dictionary[int, Vector2i] = {}
## Each route as flow cells from its burrow to the core.
var _paths: Array[PackedInt32Array] = []
## The chevrons along the routes as line segments (point pairs, world px).
var _chevrons: PackedVector2Array = PackedVector2Array()


func _init(world: GpuWorld = null) -> void:
	id = &"routes"
	title = "Enemy routes"
	hint = "The way ground enemies walk from each front, nest and den to the core. Closer to the right end of the scale where more routes meet."
	refresh_seconds = 2.0
	_world = world
	if world != null:
		cell = world.cell_px
		world.flow_read.connect(_on_flow_read)
	use_palette(OverlayPalette.preset())
	legend_low = "1 burrow"
	legend_high = "%d+" % MANY


func use_palette(palette: OverlayPalette) -> void:
	ramp = OverlayPalette.for_lines(palette.good_to_bad)
	drop_build()


func shown(on: bool) -> void:
	_asked = false
	if on:
		drop_build() # Traced before it was hidden.


## Asks for the flow field; the picture follows in built_field() some frames after it arrives.
func field() -> Image:
	if _world != null:
		_asked = true
		_world.request_flow_read()
	return null


func _on_flow_read(dist: PackedFloat32Array) -> void:
	var size: int = _world.flow_size()
	if not _asked or dist.size() != size * size:
		return
	# Copies of the burrows and the ramp: the main thread uses its own while the worker reads.
	var colors: Gradient = ramp.duplicate() as Gradient
	if start_build(RoutesLayer._build.bind(dist, size, maxf(cell, 1.0), _world.structure_positions.duplicate(), colors)):
		_asked = false


# On a worker thread: every burrow's route, what the tooltip and marks need, and the picture.
static func _build(dist: PackedFloat32Array, size: int, c: float, burrows: Dictionary[int, Vector2],
		colors: Gradient) -> Dictionary:
	var route_counts: PackedByteArray = PackedByteArray()
	route_counts.resize(size * size)
	var sources: Dictionary[int, Vector2i] = {}
	var paths: Array[PackedInt32Array] = []
	for slot: int in burrows:
		var at: Vector2 = burrows[slot]
		var start: Vector2i = Vector2i(floori(at.x / c), floori(at.y / c))
		var path: PackedInt32Array = trace_route(dist, size, start)
		if path.size() < 2:
			continue
		paths.append(path)
		var den: bool = slot >= GpuWorld.NEST_SLOTS
		for index: int in path:
			route_counts[index] = mini(route_counts[index] + 1, 255)
			var had: Vector2i = sources.get(index, Vector2i.ZERO)
			sources[index] = had + (Vector2i(0, 1) if den else Vector2i(1, 0))
	return {size = size, counts = route_counts, sources = sources, paths = paths,
		chevrons = chevron_lines(paths, size, c), image = to_image(route_counts, size, colors)}


func _take_build(built: Variant) -> Image:
	_size = built.size
	counts = built.counts
	_sources_at = built.sources
	_paths = built.paths
	_chevrons = built.chevrons
	return built.image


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
	return "" if best == Vector2i.ZERO else route_text(best, _world != null and _world.is_front(0))


## The tooltip line for a cell on the routes of [param sources].x nests (or fronts, with
## [param fronts]) and .y dens.
static func route_text(sources: Vector2i, fronts: bool = false) -> String:
	var parts: PackedStringArray = PackedStringArray()
	if sources.x > 0:
		parts.append("%d %s%s" % [sources.x, "front" if fronts else "nest", "" if sources.x == 1 else "s"])
	if sources.y > 0:
		parts.append("%d den%s" % [sources.y, "" if sources.y == 1 else "s"])
	return "Enemy route from %s" % " and ".join(parts)


func draw_marks(canvas: CanvasItem) -> void:
	if not _chevrons.is_empty():
		canvas.draw_multiline(_chevrons, ramp.sample(1.0), 1.0)


## The chevrons along [param paths] (cells of [param c] world px on a [param size]² grid) as
## line segments, two per chevron, pointing the way the route goes.
static func chevron_lines(paths: Array[PackedInt32Array], size: int, c: float) -> PackedVector2Array:
	var lines: PackedVector2Array = PackedVector2Array()
	for path: PackedInt32Array in paths:
		for i: int in range(floori(CHEVRON_EVERY * 0.5), path.size() - 1, CHEVRON_EVERY):
			var here: Vector2 = _middle(path[i], size, c)
			var there: Vector2 = _middle(path[mini(i + 2, path.size() - 1)], size, c)
			if there == here:
				continue
			var dir: Vector2 = (there - here).normalized()
			var side: Vector2 = dir.orthogonal() * c * 0.6
			var tip: Vector2 = here + dir * c * 0.6
			var back: Vector2 = here - dir * c * 0.4
			lines.append_array([back + side, tip, tip, back - side])
	return lines


static func _middle(index: int, size: int, c: float) -> Vector2:
	return (Vector2(index % size, floori(index / float(size))) + Vector2(0.5, 0.5)) * c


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


## Routes per cell as a picture: a route cell colored along [param colors] by how many share it, with a
## soft edge on the cells round it.
static func to_image(route_counts: PackedByteArray, size: int, colors: Gradient) -> Image:
	var image: Image = Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	for index: int in route_counts.size():
		var count: int = route_counts[index]
		if count == 0:
			continue
		var color: Color = colors.sample(clampf((count - 1) / float(MANY - 1), 0.0, 1.0))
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
