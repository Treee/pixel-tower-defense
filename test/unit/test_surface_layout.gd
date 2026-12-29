extends GutTest
## The surface world's plan (SurfaceLayout, user 2026-12-21): biome regions by distance from
## the core (Meadow round it, harsher farther out) and clearings for nests and dens, spaced
## apart, the first nests spread round the core, each claimed once.

const SIZE: int = 1024
const HOLLOW: float = 60.0
const SEEDS: Array[int] = [1, 2, 3, 4, 5]


func _settings() -> TerrainSettings:
	var settings: TerrainSettings = TerrainSettings.new()
	settings.surface_biomes = true
	return settings


func _layout(map_seed: int = 7) -> SurfaceLayout:
	return SurfaceLayout.generate(_settings(), map_seed, SIZE, HOLLOW)


func test_the_same_seed_gives_the_same_plan() -> void:
	var first: SurfaceLayout = _layout(7)
	var again: SurfaceLayout = _layout(7)
	var other: SurfaceLayout = _layout(8)
	assert_eq(first.regions_to_bytes(), again.regions_to_bytes())
	assert_eq(first.sites_to_bytes(64), again.sites_to_bytes(64))
	assert_ne(first.regions_to_bytes(), other.regions_to_bytes())


func test_the_grid_covers_the_map() -> void:
	var layout: SurfaceLayout = _layout()
	assert_eq(layout.region_count(), layout.side * layout.side)
	assert_gte(layout.side * layout.region_size, float(SIZE))
	assert_eq(layout.regions_to_bytes().size(), layout.region_count() * SurfaceLayout.REGION_BYTES)


func test_meadow_all_round_the_core() -> void:
	var settings: TerrainSettings = _settings()
	for map_seed: int in SEEDS:
		var layout: SurfaceLayout = _layout(map_seed)
		for i: int in layout.region_count():
			if layout.distance_share(layout.seeds[i]) < settings.meadow_share:
				assert_eq(layout.biomes[i], BiomeCatalog.MEADOW, "region %d near the core" % i)
		assert_eq(layout.biome_at(layout.center), BiomeCatalog.MEADOW)


func test_every_biome_lies_in_its_distance_band() -> void:
	var settings: TerrainSettings = _settings()
	for map_seed: int in SEEDS:
		var layout: SurfaceLayout = _layout(map_seed)
		for i: int in layout.region_count():
			var share: float = layout.distance_share(layout.seeds[i])
			if share >= settings.meadow_share:
				var biome: int = layout.biomes[i]
				assert_true(BiomeCatalog.allowed_at(biome, share) or share >= BiomeCatalog.MAX_DISTANCE[biome],
					"%s at %.2f" % [BiomeCatalog.name_of(biome), share])


func test_biomes_get_harsher_farther_out() -> void:
	# The average id (Meadow 0 ... Volcanic 4) of the near half of the regions is below the far half's.
	var near_sum: float = 0.0
	var near_count: int = 0
	var far_sum: float = 0.0
	var far_count: int = 0
	var volcanic_near: int = 0
	for map_seed: int in SEEDS:
		var layout: SurfaceLayout = _layout(map_seed)
		for i: int in layout.region_count():
			var share: float = layout.distance_share(layout.seeds[i])
			if share < 0.7:
				near_sum += layout.biomes[i]
				near_count += 1
				if layout.biomes[i] == BiomeCatalog.VOLCANIC:
					volcanic_near += 1
			else:
				far_sum += layout.biomes[i]
				far_count += 1
	assert_lt(near_sum / near_count + 1.0, far_sum / far_count, "far regions are clearly harsher")
	assert_eq(volcanic_near, 0, "no volcanic land near the core")


func test_every_biome_shows_up() -> void:
	var seen: Dictionary[int, bool] = {}
	for map_seed: int in SEEDS:
		var layout: SurfaceLayout = _layout(map_seed)
		for biome: int in layout.biomes:
			seen[biome] = true
	assert_eq(seen.size(), BiomeCatalog.count())


func test_sites_are_spaced_inside_the_map_and_off_the_plateau() -> void:
	var settings: TerrainSettings = _settings()
	for map_seed: int in SEEDS:
		var layout: SurfaceLayout = _layout(map_seed)
		assert_eq(layout.sites.size(), settings.nest_sites + settings.den_sites, "seed %d placed every site" % map_seed)
		for i: int in layout.sites.size():
			var site: SurfaceLayout.Site = layout.sites[i]
			var at: Vector2 = site.position
			assert_true(at.x > site.radius and at.y > site.radius and at.x < SIZE - site.radius and at.y < SIZE - site.radius)
			assert_gt(at.distance_to(layout.center), HOLLOW + site.radius * 2.0)
			for j: int in range(i + 1, layout.sites.size()):
				assert_gte(at.distance_to(layout.sites[j].position), settings.site_spacing)


func test_the_first_nests_are_near_and_spread_round_the_core() -> void:
	var settings: TerrainSettings = _settings()
	for map_seed: int in SEEDS:
		var layout: SurfaceLayout = _layout(map_seed)
		var angles: Array[float] = []
		for i: int in settings.first_nests:
			var site: SurfaceLayout.Site = layout.sites[i]
			assert_true(site.is_nest)
			assert_lt(layout.distance_share(site.position), settings.nest_near + SurfaceLayout.FIRST_BAND + 0.01)
			angles.append((site.position - layout.center).angle())
		for i: int in angles.size():
			for j: int in range(i + 1, angles.size()):
				assert_gte(absf(angle_difference(angles[i], angles[j])), SurfaceLayout.FIRST_NEST_ANGLE - 0.001)


func test_dens_lie_farther_out_than_the_near_band() -> void:
	var settings: TerrainSettings = _settings()
	var layout: SurfaceLayout = _layout()
	for site: SurfaceLayout.Site in layout.sites:
		if not site.is_nest:
			assert_gte(layout.distance_share(site.position), settings.den_near - 0.001)


func test_sites_are_claimed_once_by_kind_nearest_first() -> void:
	var layout: SurfaceLayout = _layout()
	var first: Vector2 = layout.claim(0, 0.0, true)
	assert_ne(first, Vector2.INF)
	var first_site: SurfaceLayout.Site = null
	for site: SurfaceLayout.Site in layout.sites:
		if site.position == first:
			first_site = site
	assert_true(first_site.is_nest, "a nest gets a nest site")
	assert_ne(layout.claim(1, 0.0, true), first, "a site is used once")
	var den: Vector2 = layout.claim(8, PI, false)
	for site: SurfaceLayout.Site in layout.sites:
		if site.position == den:
			assert_false(site.is_nest, "a den gets a den site")
	# Claim the rest: every nest site once, then none.
	var settings: TerrainSettings = _settings()
	for slot: int in range(2, settings.nest_sites):
		assert_ne(layout.claim(slot, 1.0, true), Vector2.INF)
	assert_eq(layout.claim(99, 1.0, true), Vector2.INF)


func test_a_nest_claims_a_near_site_in_its_direction() -> void:
	var layout: SurfaceLayout = _layout()
	var near: SurfaceLayout.Site = layout.sites[0] # A first nest: in the near band.
	var at: Vector2 = layout.claim(0, (near.position - layout.center).angle(), true)
	assert_eq(at, near.position)


func test_every_map_has_two_vents_in_its_meadow() -> void:
	for map_seed: int in 40:
		var layout: SurfaceLayout = _layout(map_seed)
		assert_eq(layout.vents.size(), 2, "seed %d" % map_seed)
		for spot: VentSpot in layout.vents:
			var at: Vector2 = layout.center + Vector2(spot.offset)
			assert_eq(layout.biome_at(at), BiomeCatalog.MEADOW)
			assert_gt(at.distance_to(layout.center), HOLLOW + 20.0, "clear of the hollow")
			for site: SurfaceLayout.Site in layout.sites:
				assert_gt(at.distance_to(site.position), site.radius + SurfaceLayout.VENT_CLEARING, "clear of nests and dens")
	assert_ne(_layout(1).vents[0].gas, _layout(1).vents[1].gas, "one of each gas")
