extends GutTest
## The pixel horde's cell maths on the CPU side (HordeLayer mirrors horde_common.glslinc and
## take_damage in horde.glsl): packing a stack, and damage turning into kills with the top
## enemy's wound carrying over.


func test_a_stack_packs_and_unpacks() -> void:
	var cell: int = HordeLayer.make_stack(37, 0x21, 12345)
	assert_eq(HordeLayer.count_of(cell), 37)
	assert_eq(HordeLayer.group_of(cell), 0x21)
	assert_eq(HordeLayer.wound_of(cell), 12345)
	assert_eq(HordeLayer.make_stack(0, 3, 100), 0, "an empty stack is an empty cell")
	assert_eq(HordeLayer.count_of(HordeLayer.make_stack(400, 0, 0)), 255, "a stack holds at most 255")


func test_a_small_hit_only_wounds_the_top_enemy() -> void:
	var result: Vector2i = HordeLayer.take_damage(HordeLayer.make_stack(10, 0, 0), 0.25, 1.0)
	assert_eq(result.y, 0, "nobody died")
	assert_eq(HordeLayer.count_of(result.x), 10)
	assert_almost_eq(HordeLayer.wound_of(result.x) / 65536.0, 0.25, 0.001, "the top enemy carries a quarter wound")


func test_wounds_add_up_to_a_kill() -> void:
	var cell: int = HordeLayer.make_stack(10, 0, 0)
	for i: int in 3:
		cell = HordeLayer.take_damage(cell, 0.3, 1.0).x
	var result: Vector2i = HordeLayer.take_damage(cell, 0.3, 1.0)
	assert_eq(result.y, 1, "four hits of 0.3 kill one enemy of 1 HP")
	assert_almost_eq(HordeLayer.wound_of(result.x) / 65536.0, 0.2, 0.001, "the leftover 0.2 wounds the next one")


func test_one_big_hit_kills_several_and_overkill_carries_on() -> void:
	var result: Vector2i = HordeLayer.take_damage(HordeLayer.make_stack(10, 0, 0), 7.5, 2.0)
	assert_eq(result.y, 3, "7.5 damage kills three enemies of 2 HP")
	assert_eq(HordeLayer.count_of(result.x), 7)
	assert_almost_eq(HordeLayer.wound_of(result.x) / 65536.0, 0.75, 0.001, "1.5 left over wounds the fourth by 75%")


func test_damage_past_the_stack_empties_it() -> void:
	var result: Vector2i = HordeLayer.take_damage(HordeLayer.make_stack(5, 0, 0), 1000.0, 1.0)
	assert_eq(result.y, 5, "only the five there die")
	assert_eq(result.x, 0, "the pixel is empty, no wound left behind")


func test_no_damage_changes_nothing() -> void:
	var cell: int = HordeLayer.make_stack(8, 1, 500)
	assert_eq(HordeLayer.take_damage(cell, 0.0, 1.0), Vector2i(cell, 0))


func test_a_kind_record_holds_the_variant_numbers() -> void:
	var swarm: EnemyVariant = EnemyVariant.new(EnemyCatalog.SWARM)
	var bytes: PackedByteArray = HordeLayer.kind_bytes(swarm, 2.0)
	assert_eq(bytes.size(), HordeLayer.KIND_BYTES)
	assert_almost_eq(bytes.decode_float(16), swarm.max_hp(2.0), 0.0001, "HP at the wave's scale")
	assert_almost_eq(bytes.decode_float(0), swarm.resist().x, 0.0001, "bludgeon resist first")
	assert_eq(bytes.decode_u32(32), swarm.core_damage())


func test_the_horde_shaders_compile() -> void:
	for path: String in ["res://prototype/perf/shaders/horde.glsl", "res://prototype/perf/shaders/turrets.glsl",
			"res://prototype/perf/shaders/bullets.glsl"]:
		var file: RDShaderFile = load(path)
		assert_eq(file.get_spirv().compile_error_compute, "", path)
