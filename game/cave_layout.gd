class_name CaveLayout
extends StructureSites
## The underground world's plan (user, 2026-12-17; DESIGN.md "Stream, surges and noise"): the
## core's hollow with an ore deposit, closed by a shell of solid rock; beyond it caverns of
## different sizes (a few huge) joined by winding tunnels; sealed pockets (no tunnel reaches
## them) for nests and dens, the first one just past the shell. Everything else is rock out to
## the map's bedrock edge.
##
## Built on the CPU from the seed, so the same map always gets the same plan, and the game
## knows where every pocket is. GpuWorld uploads [method to_bytes] to world_generate.glsl,
## which carves the shapes with noise-roughened edges.

## Shape kinds in the GPU record (CAVE_* in world_generate.glsl).
const OPEN: int = 0
const ORE: int = 1
## Bytes per shape in the GPU buffer: a, b, radius, rough, kind, pad.
const SHAPE_BYTES: int = 32
## Tunnel pieces no longer than this (px) after winding.
const TUNNEL_PIECE: float = 18.0
## Tries per cavern and for all pockets together.
const CAVERN_TRIES: int = 80
const POCKET_TRIES: int = 1500
## Least distance between pocket centers, in pocket radii.
const POCKET_SPACING: float = 3.0
## How far noise moves a cavern's edge, as a share of its radius (most CAVERN_ROUGH_MAX px), and
## a tunnel's or pocket's edge (px).
const CAVERN_ROUGH: float = 0.3
const CAVERN_ROUGH_MAX: float = 14.0
const TUNNEL_ROUGH: float = 2.0
const POCKET_ROUGH: float = 3.0


## A piece of open ground: everything within [member radius] of the segment a-b (a circle
## when a == b), its edge moved up to [member rough] px by noise.
class Shape:
	var a: Vector2
	var b: Vector2
	var radius: float
	var rough: float
	var kind: int

	func _init(from: Vector2, to: Vector2, size: float, roughness: float, shape_kind: int = OPEN) -> void:
		a = from
		b = to
		radius = size
		rough = roughness
		kind = shape_kind

	## Distance from [param q] to the shape's edge (negative inside), without the noise.
	func distance_to(q: Vector2) -> float:
		return CaveLayout.segment_distance(q, a, b) - radius


var center: Vector2
var map_size: int
## The hollow's radius (GpuWorld.clear_radius) and where the shell's rock ends.
var hollow: float
var shell_outer: float
var caverns: Array[Shape] = []
## Tunnel pieces, each tunnel a chain of them.
var tunnels: Array[Shape] = []
## Pairs of cavern indices joined by a tunnel.
var links: Array[Vector2i] = []
var pockets: Array[Shape] = []
## The pocket just past the shell (index in pockets, -1 if none fit).
var first_pocket: int = -1
var ore_deposit: Shape = null
## One deposit per pocket (same index), on its far wall from the core; empty with no
## pocket_ore_radius.
var pocket_deposits: Array[Shape] = []
# Pocket index -> the structure slot that took it (pockets are used once).
var _claimed: Dictionary[int, int] = {}


## Lays out a map of [param size] px for [param settings] and [param map_seed], with the
## core's hollow [param hollow_radius] px across from the center.
static func generate(settings: TerrainSettings, map_seed: int, size: int, hollow_radius: float) -> CaveLayout:
	var layout: CaveLayout = CaveLayout.new()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash([map_seed, "caves"])
	layout.map_size = size
	layout.center = Vector2(size, size) * 0.5
	layout.hollow = hollow_radius
	layout.shell_outer = hollow_radius + settings.shell_thickness
	layout._place_ore(settings, rng)
	layout._place_caverns(settings, rng)
	layout._join_caverns(settings, rng)
	layout._place_first_pocket(settings, rng)
	layout._place_pockets(settings, rng)
	return layout


## Distance from [param q] to the segment [param a]-[param b].
static func segment_distance(q: Vector2, a: Vector2, b: Vector2) -> float:
	var ab: Vector2 = b - a
	var length_squared: float = ab.length_squared()
	if length_squared < 0.0001:
		return q.distance_to(a)
	var t: float = clampf((q - a).dot(ab) / length_squared, 0.0, 1.0)
	return q.distance_to(a + ab * t)


## Every shape the GPU carves: caverns, tunnels, pockets, the ore deposits.
func shapes() -> Array[Shape]:
	var all: Array[Shape] = []
	all.append_array(caverns)
	all.append_array(tunnels)
	all.append_array(pockets)
	all.append_array(pocket_deposits)
	if ore_deposit != null:
		all.append(ore_deposit)
	return all


## The shapes as the GPU buffer (SHAPE_BYTES each), at most [param max_shapes] of them.
func to_bytes(max_shapes: int) -> PackedByteArray:
	var list: Array[Shape] = shapes()
	var count: int = mini(list.size(), max_shapes)
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(count * SHAPE_BYTES)
	for i: int in count:
		var shape: Shape = list[i]
		var at: int = i * SHAPE_BYTES
		bytes.encode_float(at, shape.a.x)
		bytes.encode_float(at + 4, shape.a.y)
		bytes.encode_float(at + 8, shape.b.x)
		bytes.encode_float(at + 12, shape.b.y)
		bytes.encode_float(at + 16, shape.radius)
		bytes.encode_float(at + 20, shape.rough)
		bytes.encode_u32(at + 24, shape.kind)
	return bytes


## Least distance from [param q] to any cavern or tunnel at its widest (its edge pushed out by
## its full roughness; negative inside one).
func open_distance(q: Vector2) -> float:
	var nearest: float = INF
	for shape: Shape in caverns:
		nearest = minf(nearest, shape.distance_to(q) - shape.rough)
	for shape: Shape in tunnels:
		nearest = minf(nearest, shape.distance_to(q) - shape.rough)
	return nearest


## Takes a free pocket for structure [param slot] near [param angle] (a direction from the
## core) and returns its center (Vector2.INF when none is left). [param first] asks for the
## pocket past the shell while nobody has had it; otherwise the free pocket nearest in
## direction, the nearer to the core of two alike. Pockets are used once, so a destroyed nest's
## replacement goes elsewhere.
func claim_pocket(slot: int, angle: float, first: bool) -> Vector2:
	if first and first_pocket >= 0 and not _claimed.has(first_pocket):
		_claimed[first_pocket] = slot
		return pockets[first_pocket].a
	var best: int = -1
	var best_score: float = INF
	for index: int in pockets.size():
		if index == first_pocket or _claimed.has(index):
			continue
		var at: Vector2 = pockets[index].a
		# A radian off in direction weighs like 400 px further out.
		var score: float = absf(angle_difference(angle, (at - center).angle())) * 400.0 + at.distance_to(center) * 0.2
		if score < best_score:
			best_score = score
			best = index
	if best < 0:
		return Vector2.INF
	_claimed[best] = slot
	return pockets[best].a


## StructureSites: a nest gets the pocket past the shell while it is free.
func claim(slot: int, angle: float, is_nest: bool) -> Vector2:
	return claim_pocket(slot, angle, is_nest)


## Pockets nobody has claimed yet (the first one included while free).
func free_pockets() -> int:
	return pockets.size() - _claimed.size()


func _place_ore(settings: TerrainSettings, rng: RandomNumberGenerator) -> void:
	if settings.hollow_ore_radius <= 0.0:
		return
	var angle: float = rng.randf_range(-PI, PI)
	var at: Vector2 = center + Vector2.from_angle(angle) * hollow * 0.6
	ore_deposit = Shape.new(at, at, settings.hollow_ore_radius, 2.0, ORE)


func _place_caverns(settings: TerrainSettings, rng: RandomNumberGenerator) -> void:
	for i: int in settings.huge_caverns:
		_try_cavern(settings, rng, settings.huge_radius * rng.randf_range(0.8, 1.1))
	for i: int in settings.cavern_count:
		# Squared: small caverns are commoner than big ones.
		var share: float = rng.randf() * rng.randf()
		_try_cavern(settings, rng, lerpf(settings.cavern_min_radius, settings.cavern_max_radius, share))


func _try_cavern(settings: TerrainSettings, rng: RandomNumberGenerator, radius: float) -> void:
	var edge: float = settings.bedrock_border + 6.0
	for attempt: int in CAVERN_TRIES:
		var at: Vector2 = Vector2(rng.randf_range(edge + radius, map_size - edge - radius),
			rng.randf_range(edge + radius, map_size - edge - radius))
		if at.distance_to(center) - radius < shell_outer + settings.cavern_gap:
			continue
		var fits: bool = true
		for other: Shape in caverns:
			if at.distance_to(other.a) - radius - other.radius < settings.cavern_gap:
				fits = false
				break
		if fits:
			caverns.append(Shape.new(at, at, radius, minf(radius * CAVERN_ROUGH, CAVERN_ROUGH_MAX)))
			return


# A spanning tree of tunnels (Prim's, shortest first) so every cavern is reachable from every
# other, then a share of loops between near neighbors. No tunnel crosses the shell.
func _join_caverns(settings: TerrainSettings, rng: RandomNumberGenerator) -> void:
	var count: int = caverns.size()
	if count < 2:
		return
	var joined: Array[bool] = []
	joined.resize(count)
	joined.fill(false)
	joined[0] = true
	var linked: Dictionary[Vector2i, bool] = {}
	for step: int in count - 1:
		var best: Vector2i = Vector2i(-1, -1)
		var best_length: float = INF
		for i: int in count:
			if not joined[i]:
				continue
			for j: int in count:
				if joined[j]:
					continue
				var length: float = caverns[i].a.distance_to(caverns[j].a)
				if length < best_length and _clear_of_shell(caverns[i].a, caverns[j].a, settings):
					best_length = length
					best = Vector2i(i, j)
		if best.x < 0:
			break # The rest can't be reached without crossing the shell.
		joined[best.y] = true
		linked[best] = true
		linked[Vector2i(best.y, best.x)] = true
		_dig_tunnel(best.x, best.y, settings, rng)
	# Loops: each cavern may get a tunnel to one of its three nearest neighbors.
	for i: int in count:
		if rng.randf() >= settings.tunnel_loops:
			continue
		var near: Array[int] = []
		for j: int in count:
			if j != i:
				near.append(j)
		near.sort_custom(func(x: int, y: int) -> bool:
			return caverns[i].a.distance_squared_to(caverns[x].a) < caverns[i].a.distance_squared_to(caverns[y].a))
		var j: int = near[rng.randi_range(0, mini(2, near.size() - 1))]
		if not linked.has(Vector2i(i, j)) and _clear_of_shell(caverns[i].a, caverns[j].a, settings):
			linked[Vector2i(i, j)] = true
			linked[Vector2i(j, i)] = true
			_dig_tunnel(i, j, settings, rng)


func _clear_of_shell(a: Vector2, b: Vector2, settings: TerrainSettings) -> bool:
	return segment_distance(center, a, b) >= shell_outer + settings.tunnel_max_width


# A winding tunnel between caverns [param from] and [param to]: the straight line, split again
# and again with each middle point pushed sideways, then kept out of the shell and the border.
func _dig_tunnel(from: int, to: int, settings: TerrainSettings, rng: RandomNumberGenerator) -> void:
	links.append(Vector2i(from, to))
	var points: Array[Vector2] = [caverns[from].a, caverns[to].a]
	var longest: float = points[0].distance_to(points[1])
	while longest > TUNNEL_PIECE:
		var next: Array[Vector2] = [points[0]]
		longest = 0.0
		for i: int in points.size() - 1:
			var a: Vector2 = points[i]
			var b: Vector2 = points[i + 1]
			var side: Vector2 = (b - a).orthogonal().normalized()
			var middle: Vector2 = (a + b) * 0.5 + side * rng.randf_range(-0.5, 0.5) * a.distance_to(b) * settings.tunnel_wind
			next.append(_keep_out(middle, settings))
			next.append(b)
			longest = maxf(longest, a.distance_to(b) * 0.5)
		points = next
	var width: float = rng.randf_range(settings.tunnel_min_width, settings.tunnel_max_width)
	for i: int in points.size() - 1:
		tunnels.append(Shape.new(points[i], points[i + 1], width * 0.5, TUNNEL_ROUGH))


func _keep_out(q: Vector2, settings: TerrainSettings) -> Vector2:
	var least: float = shell_outer + settings.tunnel_max_width
	var from_center: Vector2 = q - center
	if from_center.length() < least:
		q = center + from_center.normalized() * least
	var edge: float = settings.bedrock_border + settings.tunnel_max_width
	return q.clamp(Vector2(edge, edge), Vector2(map_size - edge, map_size - edge))


# The pocket just past the shell: the direction (of 48 tried) with the most rock round it.
func _place_first_pocket(settings: TerrainSettings, rng: RandomNumberGenerator) -> void:
	var radius: float = settings.pocket_radius
	var distance: float = shell_outer + radius
	var offset: float = rng.randf_range(-PI, PI)
	var best: Vector2 = Vector2.INF
	var best_room: float = -INF
	for i: int in 48:
		var at: Vector2 = center + Vector2.from_angle(offset + i * TAU / 48.0) * distance
		var room: float = open_distance(at) - radius
		if room > best_room:
			best_room = room
			best = at
	if best != Vector2.INF and _inside_map(best, radius, settings):
		first_pocket = pockets.size()
		_add_pocket(best, radius, settings)


func _place_pockets(settings: TerrainSettings, rng: RandomNumberGenerator) -> void:
	var radius: float = settings.pocket_radius
	var inner: float = shell_outer + radius * 2.0
	var outer: float = map_size * 0.5 * sqrt(2.0)
	for attempt: int in POCKET_TRIES:
		if pockets.size() >= settings.pocket_count + (1 if first_pocket >= 0 else 0):
			return
		var at: Vector2 = center + Vector2.from_angle(rng.randf_range(-PI, PI)) * rng.randf_range(inner, outer)
		if not _inside_map(at, radius, settings):
			continue
		var apart: bool = true
		for other: Shape in pockets:
			if at.distance_to(other.a) < radius * POCKET_SPACING:
				apart = false
				break
		# The cheap test first: the rock check walks every tunnel piece.
		if apart and open_distance(at) - radius - POCKET_ROUGH >= settings.pocket_wall:
			_add_pocket(at, radius, settings)


# A pocket at [param at], and its ore deposit sunk into the far wall (away from the core, where
# a corridor dug from the hollow doesn't arrive), clear of the nest or den in the middle.
func _add_pocket(at: Vector2, radius: float, settings: TerrainSettings) -> void:
	pockets.append(Shape.new(at, at, radius, POCKET_ROUGH))
	if settings.pocket_ore_radius <= 0.0:
		return
	var spot: Vector2 = at + center.direction_to(at) * (radius - settings.pocket_ore_radius * 0.3)
	pocket_deposits.append(Shape.new(spot, spot, settings.pocket_ore_radius, 1.5, ORE))


func _inside_map(at: Vector2, radius: float, settings: TerrainSettings) -> bool:
	var edge: float = settings.bedrock_border + radius + POCKET_ROUGH + 4.0
	return at.x >= edge and at.y >= edge and at.x <= map_size - edge and at.y <= map_size - edge
