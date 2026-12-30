extends ScenarioTest
## Map overlays in the whole game (DESIGN.md "Overlays"): Enemy routes follow walls, Fighting
## heat shows every front, Firepower follows small changes in a big base. (Build speed under an
## EMP: test_power_scenarios.gd.)

## A burrow stand-in east of the core, and a wall between them.
const BURROW: Vector2 = Vector2(80, 0)
const WALL_X: int = 45
const WALL_HALF: int = 50
## A front with many guns and enemies, and one with a single gun and few.
const BIG_FRONT: Vector2 = Vector2(60, 0)
const SMALL_FRONT: Vector2 = Vector2(-60, 0)


func _paint_wall(from_y: int, to_y: int, material: int) -> void:
	for y: int in range(from_y, to_y + 1, 2):
		world.paint(Vector2i(core_at) + Vector2i(WALL_X, y), 2, material)


# The route from BURROW as the overlay traces it now, once the field had time to settle.
func _route_now(layer: RoutesLayer) -> PackedInt32Array:
	await run_for(4.0)
	world.structure_positions.clear()
	world.structure_positions[0] = core_at + BURROW
	layer.field()
	await world.flow_read
	layer.built_field(true)
	return layer._paths[0] if not layer._paths.is_empty() else PackedInt32Array()


# The furthest a route strays above or below the core's row, in px.
func _detour(path: PackedInt32Array) -> float:
	var furthest: float = 0.0
	for index: int in path:
		furthest = maxf(furthest, absf(floori(index / float(world.flow_size())) * world.cell_px - core_at.y))
	return furthest


# Whether the tooltip names a route anywhere on the wall's line, clear of its ends.
func _named_at_the_wall(layer: RoutesLayer) -> bool:
	for y: int in range(-WALL_HALF + 6, WALL_HALF - 5):
		if not layer.value_at(core_at + Vector2(WALL_X, y)).is_empty():
			return true
	return false


func test_routes_move_as_walls_go_up() -> void:
	await start_game()
	var layer: RoutesLayer = RoutesLayer.new(world)
	var direct: PackedInt32Array = await _route_now(layer)
	assert_gt(direct.size(), 1, "there is a route")
	assert_lt(_detour(direct), 20.0, "it runs about straight on open ground")
	assert_true(_named_at_the_wall(layer), "the tooltip names the route where the wall will stand")
	_paint_wall(-WALL_HALF, WALL_HALF, PixelMaterial.WALL)
	var bent: PackedInt32Array = await _route_now(layer)
	gut.p("route: %d cells, %.0f px aside; with the wall %d cells, %.0f px aside" % [
		direct.size(), _detour(direct), bent.size(), _detour(bent)])
	assert_gt(_detour(bent), WALL_HALF - 4.0, "the wall sends it round its end")
	assert_false(_named_at_the_wall(layer), "no route through the wall")
	_paint_wall(-6, 6, PixelMaterial.EMPTY)
	var gap: PackedInt32Array = await _route_now(layer)
	assert_lt(_detour(gap), 20.0, "a gap brings it back through the middle")


func test_fighting_heat_shows_a_small_front_beside_a_big_one() -> void:
	await start_game()
	for y: int in range(-3, 4):
		place_built(BIG_FRONT + Vector2(-8, y * 8), BuildingCatalog.GUN)
	var lone: int = place_built(SMALL_FRONT + Vector2(8, 0), BuildingCatalog.GUN)
	assert_ne(lone, BuildingLayout.NO_BUILDING, "the lone gun fits")
	var armed: bool = await run_until(func() -> bool:
		return buildings.layout.slots().all(func(slot: int) -> bool: return buildings.info(slot).ammo >= 1.0), 30.0)
	assert_true(armed, "every gun has ammo")
	spawn_horde(600, BIG_FRONT + Vector2(10, 0))
	spawn_horde(30, SMALL_FRONT + Vector2(-10, 0))
	await run_for(8.0)
	var layer: FightingLayer = FightingLayer.new(main.activity)
	var image: Image = layer.field()
	var big: float = 0.0
	var small: float = 0.0
	var small_alpha: float = 0.0
	var heat: PackedFloat32Array = main.activity.values()
	for index: int in heat.size():
		var cell: Vector2i = Vector2i(index % main.activity.size(), floori(index / float(main.activity.size())))
		if (cell.x + 0.5) * layer.cell > core_at.x:
			big = maxf(big, heat[index])
		else:
			small = maxf(small, heat[index])
			small_alpha = maxf(small_alpha, image.get_pixelv(cell).a)
	gut.p("hottest cell: big front %.1f, small front %.1f (%.0f%%), drawn with alpha %.2f" % [
		big, small, small / maxf(big, 0.001) * 100.0, small_alpha])
	assert_gt(small, 0.0, "the small front saw fighting")
	assert_clearly_more(big, small, 2.0, "the fronts differ in size")
	assert_gt(small_alpha, layer.ramp.sample(0.0).a, "the small front still shows")


func test_firepower_follows_one_gun_in_a_big_base() -> void:
	await start_game()
	var last: int = BuildingLayout.NO_BUILDING
	for y: int in range(-9, 10):
		for x: int in range(-9, 10):
			var slot: int = place_built(Vector2(x, y) * 8.0, BuildingCatalog.GUN)
			last = slot if slot != BuildingLayout.NO_BUILDING else last
	var layer: FirepowerLayer = FirepowerLayer.new(buildings, world_px)
	layer.field()
	assert_not_null(layer.built_field(true), "the overlay has a picture")
	layer.field()
	assert_null(layer.built_field(true), "nothing changed: no rebuild")
	assert_true(actions.move([last] as Array[int], Vector2(0, 4)), "the corner gun moves")
	layer.field()
	assert_not_null(layer.built_field(true), "a gun moved 4 px: the picture is read again")
