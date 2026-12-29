class_name SurfaceLayout
extends StructureSites
## The surface world's plan (user, 2026-12-21; DESIGN.md "Surface world and biomes"): the map
## split into biome regions, and the clearings where nests and dens stand.
##
## Regions: one seed point per cell of a grid (region_size px), jittered inside its cell; each
## pixel belongs to the nearest seed (the GPU bends the borders with noise). A region's biome is
## picked by its distance from the core (BiomeCatalog's bands), Meadow all round the core, then
## smoothed so neighbors tend to share a biome and regions merge into bigger areas.
##
## Sites: clearings on open ground, flattened and emptied by the generator. Nests sit in a band
## at middle distance (the first few in its near edge, spread round the core), dens farther out.
##
## Built on the CPU from the seed, so the same map always gets the same plan. GpuWorld uploads
## [method regions_to_bytes] and [method sites_to_bytes] to world_generate.glsl.

## Bytes per region (seed x, y, biome, pad) and per site (x, y, radius, kind) in the GPU buffers.
const REGION_BYTES: int = 16
const SITE_BYTES: int = 16
## Site kinds in the GPU record.
const NEST: int = 0
const DEN: int = 1
const VENT: int = 2
## How far a seed may sit from its cell's middle, as a share of the cell.
const JITTER: float = 0.4
## Smoothing: rounds, and the chance a region takes its neighbors' commonest biome in a round.
const SMOOTH_ROUNDS: int = 2
const SMOOTH_CHANCE: float = 0.6
## Least angle between the first nests (radians).
const FIRST_NEST_ANGLE: float = deg_to_rad(50.0)
## How wide the band of the first nests is (share of half the map past nest_near).
const FIRST_BAND: float = 0.1
const SITE_TRIES: int = 2000
## Meadow vents: their clearing's radius (no tree crown reaches the vent), the sealed pocket round
## each, least distance from the hollow, and how far round them the ground must be Meadow (px).
const VENT_CLEARING: float = 10.0
const VENT_POCKET: float = 5.0
const VENT_FROM_HOLLOW: float = 25.0
const VENT_MEADOW: float = 20.0
## Claiming: a radian off in direction weighs like this many px farther out.
const PX_PER_RADIAN: float = 120.0


## A clearing for a nest or den.
class Site:
	var position: Vector2
	var radius: float
	var is_nest: bool

	func _init(at: Vector2, size: float, nest: bool) -> void:
		position = at
		radius = size
		is_nest = nest


var center: Vector2
var map_size: int
var region_size: float
## Regions per side of the grid.
var side: int
## Each region's seed point and biome (row-major, side × side).
var seeds: PackedVector2Array = PackedVector2Array()
var biomes: PackedInt32Array = PackedInt32Array()
var sites: Array[Site] = []
## Vents every map gets in its Meadow (user, 2026-12-28), offsets counted from the core. They
## stand in small clearings of their own; GpuWorld places them after the map is made.
var vents: Array[VentSpot] = []
# Site index -> the structure slot that took it.
var _claimed: Dictionary[int, int] = {}
# Least distance between two sites (TerrainSettings.site_spacing).
var _spacing: float = 56.0


## Lays out a map of [param size] px for [param settings] and [param map_seed], with the
## core's plateau [param hollow_radius] px across from the center.
static func generate(settings: TerrainSettings, map_seed: int, size: int, hollow_radius: float) -> SurfaceLayout:
	var layout: SurfaceLayout = SurfaceLayout.new()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash([map_seed, "surface"])
	layout.map_size = size
	layout.center = Vector2(size, size) * 0.5
	layout.region_size = settings.region_size
	layout.side = ceili(size / settings.region_size)
	layout._spacing = settings.site_spacing
	layout._place_regions(settings, rng)
	layout._smooth(settings, rng)
	layout._place_sites(settings, rng, hollow_radius)
	layout._place_vents(settings, map_seed, hollow_radius)
	return layout


## Distance of [param q] from the core as a share of half the map (1 = the middle of an edge).
func distance_share(q: Vector2) -> float:
	return q.distance_to(center) / (map_size * 0.5)


func region_count() -> int:
	return seeds.size()


## The biome of the region whose seed is nearest [param q] (without the GPU's bent borders).
func biome_at(q: Vector2) -> int:
	var cell: Vector2i = Vector2i((q / region_size).floor())
	var best: int = -1
	var best_distance: float = INF
	for y: int in range(cell.y - 2, cell.y + 3):
		for x: int in range(cell.x - 2, cell.x + 3):
			if x < 0 or y < 0 or x >= side or y >= side:
				continue
			var index: int = y * side + x
			var d: float = q.distance_squared_to(seeds[index])
			if d < best_distance:
				best_distance = d
				best = index
	return biomes[best] if best >= 0 else BiomeCatalog.MEADOW


## The regions as the GPU buffer (REGION_BYTES each, row-major).
func regions_to_bytes() -> PackedByteArray:
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(seeds.size() * REGION_BYTES)
	for i: int in seeds.size():
		bytes.encode_float(i * REGION_BYTES, seeds[i].x)
		bytes.encode_float(i * REGION_BYTES + 4, seeds[i].y)
		bytes.encode_u32(i * REGION_BYTES + 8, biomes[i])
	return bytes


## The clearings as the GPU buffer (SITE_BYTES each), at most [param max_sites] of them: the sites,
## then the vents.
func sites_to_bytes(max_sites: int) -> PackedByteArray:
	var count: int = mini(sites.size() + vents.size(), max_sites)
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(count * SITE_BYTES)
	for i: int in count:
		if i >= sites.size():
			var at: Vector2 = center + Vector2(vents[i - sites.size()].offset)
			bytes.encode_float(i * SITE_BYTES, at.x)
			bytes.encode_float(i * SITE_BYTES + 4, at.y)
			bytes.encode_float(i * SITE_BYTES + 8, VENT_CLEARING)
			bytes.encode_u32(i * SITE_BYTES + 12, VENT)
			continue
		bytes.encode_float(i * SITE_BYTES, sites[i].position.x)
		bytes.encode_float(i * SITE_BYTES + 4, sites[i].position.y)
		bytes.encode_float(i * SITE_BYTES + 8, sites[i].radius)
		bytes.encode_u32(i * SITE_BYTES + 12, NEST if sites[i].is_nest else DEN)
	return bytes


## StructureSites: the free site of the right kind that is nearest in direction and distance
## (a radian off weighs like PX_PER_RADIAN px farther), so nests fill the near band first.
func claim(slot: int, angle: float, is_nest: bool) -> Vector2:
	var best: int = -1
	var best_score: float = INF
	for index: int in sites.size():
		var site: Site = sites[index]
		if site.is_nest != is_nest or _claimed.has(index):
			continue
		var offset: Vector2 = site.position - center
		var score: float = offset.length() + absf(angle_difference(angle, offset.angle())) * PX_PER_RADIAN
		if score < best_score:
			best_score = score
			best = index
	if best < 0:
		return Vector2.INF
	_claimed[best] = slot
	return sites[best].position


## Sites nobody has claimed yet.
func free_sites() -> int:
	return sites.size() - _claimed.size()


func _place_regions(settings: TerrainSettings, rng: RandomNumberGenerator) -> void:
	seeds.resize(side * side)
	biomes.resize(side * side)
	for y: int in side:
		for x: int in side:
			var middle: Vector2 = (Vector2(x, y) + Vector2(0.5, 0.5)) * region_size
			var jitter: Vector2 = Vector2(rng.randf_range(-JITTER, JITTER), rng.randf_range(-JITTER, JITTER))
			var at: Vector2 = middle + jitter * region_size
			seeds[y * side + x] = at
			biomes[y * side + x] = _pick_biome(distance_share(at), settings, rng)


# A biome allowed at [param share], by weight; Meadow round the core.
func _pick_biome(share: float, settings: TerrainSettings, rng: RandomNumberGenerator) -> int:
	if share < settings.meadow_share:
		return BiomeCatalog.MEADOW
	var total: float = 0.0
	for id: int in BiomeCatalog.count():
		if BiomeCatalog.allowed_at(id, share):
			total += BiomeCatalog.WEIGHT[id]
	var roll: float = rng.randf() * total
	for id: int in BiomeCatalog.count():
		if not BiomeCatalog.allowed_at(id, share):
			continue
		roll -= BiomeCatalog.WEIGHT[id]
		if roll <= 0.0:
			return id
	return BiomeCatalog.VOLCANIC # Past every band: the harshest.


# Each region may take its neighbors' commonest biome (if it is allowed where it lies), so the
# map has a few big areas instead of a patchwork.
func _smooth(settings: TerrainSettings, rng: RandomNumberGenerator) -> void:
	for round_index: int in SMOOTH_ROUNDS:
		var next: PackedInt32Array = biomes.duplicate()
		for y: int in side:
			for x: int in side:
				var index: int = y * side + x
				var share: float = distance_share(seeds[index])
				if share < settings.meadow_share or rng.randf() >= SMOOTH_CHANCE:
					continue
				var counts: Dictionary[int, int] = {}
				for n: Vector2i in [Vector2i(x - 1, y), Vector2i(x + 1, y), Vector2i(x, y - 1), Vector2i(x, y + 1)]:
					if n.x >= 0 and n.y >= 0 and n.x < side and n.y < side:
						var biome: int = biomes[n.y * side + n.x]
						counts[biome] = counts.get(biome, 0) + 1
				var common: int = biomes[index]
				for biome: int in counts:
					if counts[biome] > counts.get(common, 0):
						common = biome
				if BiomeCatalog.allowed_at(common, share):
					next[index] = common
		biomes = next


func _place_sites(settings: TerrainSettings, rng: RandomNumberGenerator, hollow_radius: float) -> void:
	var half: float = map_size * 0.5
	var radius: float = settings.site_radius
	# The first nests: in the near band, spread round the core.
	var first_angles: Array[float] = []
	for attempt: int in SITE_TRIES:
		if first_angles.size() >= settings.first_nests:
			break
		var angle: float = rng.randf_range(-PI, PI)
		var spread: bool = true
		for other: float in first_angles:
			if absf(angle_difference(angle, other)) < FIRST_NEST_ANGLE:
				spread = false
				break
		if not spread:
			continue
		var share: float = rng.randf_range(settings.nest_near, settings.nest_near + FIRST_BAND)
		var at: Vector2 = center + Vector2.from_angle(angle) * maxf(share * half, hollow_radius + radius * 3.0)
		if _fits(at, radius):
			first_angles.append(angle)
			sites.append(Site.new(at, radius, true))
	_scatter(settings.nest_sites - sites.size(), settings.nest_near, settings.nest_far, true, radius, rng, hollow_radius)
	_scatter(settings.den_sites, settings.den_near, 1.4, false, radius, rng, hollow_radius)


# [param count] more sites of one kind, between [param near] and [param far] (shares of half the
# map), spaced apart and inside the map.
func _scatter(count: int, near: float, far: float, nest: bool, radius: float, rng: RandomNumberGenerator,
		hollow_radius: float) -> void:
	var half: float = map_size * 0.5
	var placed: int = 0
	for attempt: int in SITE_TRIES:
		if placed >= count:
			return
		var share: float = rng.randf_range(near, far)
		var at: Vector2 = center + Vector2.from_angle(rng.randf_range(-PI, PI)) * share * half
		if at.distance_to(center) < hollow_radius + radius * 3.0 or not _fits(at, radius):
			continue
		sites.append(Site.new(at, radius, nest))
		placed += 1


# The Meadow's own vents, on different sides of the core, poison and explosive in turn. Their own
# dice, so the nests and dens of a seed stay where they were.
func _place_vents(settings: TerrainSettings, map_seed: int, hollow_radius: float) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash([map_seed, "vents"])
	var near: float = hollow_radius + VENT_FROM_HOLLOW
	var far: float = maxf(settings.meadow_share * map_size * 0.5, near)
	for attempt: int in SITE_TRIES:
		if vents.size() >= settings.meadow_vents:
			return
		var angle: float = rng.randf_range(-PI, PI)
		var offset: Vector2i = Vector2i((Vector2.from_angle(angle) * rng.randf_range(near, far)).round())
		var at: Vector2 = center + Vector2(offset)
		if not _fits(at, VENT_CLEARING) or not _meadow_around(at):
			continue
		var apart: bool = true
		for other: VentSpot in vents:
			apart = apart and absf(angle_difference(angle, Vector2(other.offset).angle())) >= PI / settings.meadow_vents
		if not apart:
			continue
		var spot: VentSpot = VentSpot.new()
		spot.offset = offset
		spot.gas = VentSpot.Gas.POISON if vents.size() % 2 == 0 else VentSpot.Gas.EXPLOSIVE
		spot.pocket_radius = VENT_POCKET
		vents.append(spot)


func _meadow_around(at: Vector2) -> bool:
	for step: Vector2 in [Vector2.ZERO, Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		if biome_at(at + step * VENT_MEADOW) != BiomeCatalog.MEADOW:
			return false
	return true


func _fits(at: Vector2, radius: float) -> bool:
	var edge: float = radius + 8.0
	if at.x < edge or at.y < edge or at.x > map_size - edge or at.y > map_size - edge:
		return false
	for other: Site in sites:
		if at.distance_to(other.position) < maxf(radius + other.radius, _spacing):
			return false
	return true

