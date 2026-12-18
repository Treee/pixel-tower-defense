extends GutTest
## The underground world's plan (CaveLayout, user 2026-12-17): a closed shell round the hollow,
## caverns all joined by tunnels, sealed pockets for nests and dens, the first one just past the
## shell, and pockets claimed once each.

const SIZE: int = 1024
const HOLLOW: float = 60.0


func _settings() -> TerrainSettings:
	var settings: TerrainSettings = TerrainSettings.new()
	settings.caves = true
	return settings


func _layout(map_seed: int = 7) -> CaveLayout:
	return CaveLayout.generate(_settings(), map_seed, SIZE, HOLLOW)


func test_the_same_seed_gives_the_same_plan() -> void:
	var first: CaveLayout = _layout(7)
	var again: CaveLayout = _layout(7)
	var other: CaveLayout = _layout(8)
	assert_eq(first.to_bytes(4096), again.to_bytes(4096))
	assert_ne(first.to_bytes(4096), other.to_bytes(4096))


func test_nothing_is_carved_in_the_shell() -> void:
	for map_seed: int in [1, 2, 3]:
		var layout: CaveLayout = _layout(map_seed)
		var open: Array[CaveLayout.Shape] = []
		open.append_array(layout.caverns)
		open.append_array(layout.tunnels)
		for shape: CaveLayout.Shape in open:
			var reach: float = shape.radius + shape.rough
			assert_true(CaveLayout.segment_distance(layout.center, shape.a, shape.b) - reach >= layout.shell_outer,
				"seed %d: a cavern or tunnel reaches into the shell" % map_seed)
		for pocket: CaveLayout.Shape in layout.pockets:
			assert_true(pocket.a.distance_to(layout.center) - pocket.radius - pocket.rough >= layout.hollow + 20.0,
				"seed %d: a pocket breaks into the hollow" % map_seed)


func test_there_are_caverns_of_different_sizes_with_a_few_huge() -> void:
	var settings: TerrainSettings = _settings()
	var layout: CaveLayout = _layout()
	assert_gt(layout.caverns.size(), 25, "most caverns fit")
	var huge: int = 0
	var smallest: float = INF
	for cavern: CaveLayout.Shape in layout.caverns:
		huge += 1 if cavern.radius >= settings.huge_radius * 0.8 else 0
		smallest = minf(smallest, cavern.radius)
	assert_gt(huge, 0, "at least one huge cavern")
	assert_lt(smallest, settings.cavern_max_radius * 0.5, "and small ones")


func test_every_cavern_is_reachable_from_every_other() -> void:
	for map_seed: int in [1, 2, 3, 4]:
		var layout: CaveLayout = _layout(map_seed)
		var reached: Dictionary[int, bool] = {0: true}
		var queue: Array[int] = [0]
		while not queue.is_empty():
			var at: int = queue.pop_back()
			for link: Vector2i in layout.links:
				for pair: Vector2i in [link, Vector2i(link.y, link.x)]:
					if pair.x == at and not reached.has(pair.y):
						reached[pair.y] = true
						queue.append(pair.y)
		assert_eq(reached.size(), layout.caverns.size(), "seed %d: every cavern joined" % map_seed)
		assert_gt(layout.links.size(), layout.caverns.size() - 1, "seed %d: some loops on top of the tree" % map_seed)


func test_pockets_are_sealed_and_enough_for_every_nest_and_den() -> void:
	var settings: TerrainSettings = _settings()
	for map_seed: int in [1, 2, 3]:
		var layout: CaveLayout = _layout(map_seed)
		assert_true(layout.pockets.size() >= GpuWorld.STRUCTURE_SLOTS, "seed %d: %d pockets" % [map_seed, layout.pockets.size()])
		for index: int in layout.pockets.size():
			var pocket: CaveLayout.Shape = layout.pockets[index]
			# Rock between pocket and the nearest open ground, after both edges' noise.
			var rock: float = layout.open_distance(pocket.a) - pocket.radius - pocket.rough
			var least: float = 2.0 if index == layout.first_pocket else settings.pocket_wall
			assert_true(rock >= least, "seed %d: a pocket at %s has only %.1f px of rock" % [map_seed, pocket.a, rock])


func test_the_first_pocket_sits_just_past_the_shell() -> void:
	var settings: TerrainSettings = _settings()
	var layout: CaveLayout = _layout()
	assert_gte(layout.first_pocket, 0)
	var pocket: CaveLayout.Shape = layout.pockets[layout.first_pocket]
	assert_almost_eq(pocket.a.distance_to(layout.center), HOLLOW + settings.shell_thickness + pocket.radius, 0.5)


func test_the_first_nest_takes_the_first_pocket_and_pockets_are_used_once() -> void:
	var layout: CaveLayout = _layout()
	var first: Vector2 = layout.claim_pocket(0, 0.0, true)
	assert_eq(first, layout.pockets[layout.first_pocket].a)
	var second: Vector2 = layout.claim_pocket(1, 0.0, true)
	assert_ne(second, first, "the first pocket only once")
	var taken: Dictionary[Vector2, bool] = {first: true, second: true}
	for slot: int in range(2, layout.pockets.size()):
		var at: Vector2 = layout.claim_pocket(slot, slot * 0.7, false)
		assert_false(taken.has(at), "pocket handed out twice")
		taken[at] = true
	assert_eq(layout.free_pockets(), 0)
	assert_eq(layout.claim_pocket(99, 0.0, false), Vector2.INF, "none left")


func test_a_pocket_is_picked_in_the_asked_direction() -> void:
	var layout: CaveLayout = _layout()
	for angle: float in [0.0, PI * 0.5, PI, -PI * 0.5]:
		var at: Vector2 = layout.claim_pocket(int(angle * 10.0) + 50, angle, false)
		assert_lt(absf(angle_difference(angle, (at - layout.center).angle())), 0.8,
			"a pocket roughly toward %.1f rad" % angle)


func test_the_hollow_holds_an_ore_deposit() -> void:
	var layout: CaveLayout = _layout()
	assert_not_null(layout.ore_deposit)
	assert_eq(layout.ore_deposit.kind, CaveLayout.ORE)
	assert_lt(layout.ore_deposit.a.distance_to(layout.center) + layout.ore_deposit.radius, HOLLOW)


func test_every_pocket_has_an_ore_deposit_on_its_far_wall() -> void:
	var settings: TerrainSettings = _settings()
	var layout: CaveLayout = _layout()
	assert_eq(layout.pocket_deposits.size(), layout.pockets.size())
	for index: int in layout.pockets.size():
		var pocket: CaveLayout.Shape = layout.pockets[index]
		var deposit: CaveLayout.Shape = layout.pocket_deposits[index]
		assert_eq(deposit.kind, CaveLayout.ORE)
		assert_gt(deposit.a.distance_to(layout.center), pocket.a.distance_to(layout.center) + pocket.radius * 0.5,
			"on the side away from the core")
		# Clear of the den in the middle (the bigger of nest and den, DenDirector.size 15).
		assert_gt(deposit.a.distance_to(pocket.a) - deposit.radius - deposit.rough, 7.5, "clear of the middle")
	settings.pocket_ore_radius = 0.0
	assert_eq(CaveLayout.generate(settings, 7, SIZE, HOLLOW).pocket_deposits.size(), 0, "none when switched off")


func test_the_plan_packs_into_gpu_records() -> void:
	var layout: CaveLayout = _layout()
	var bytes: PackedByteArray = layout.to_bytes(4096)
	assert_eq(bytes.size(), layout.shapes().size() * CaveLayout.SHAPE_BYTES)
	var cavern: CaveLayout.Shape = layout.caverns[0]
	assert_almost_eq(bytes.decode_float(0), cavern.a.x, 0.001)
	assert_almost_eq(bytes.decode_float(16), cavern.radius, 0.001)
	assert_eq(layout.to_bytes(3).size(), 3 * CaveLayout.SHAPE_BYTES, "capped")
