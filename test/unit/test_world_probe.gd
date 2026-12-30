extends GutTest
## The world probe's result (ground and enemies under the cursor) and the words shown for it:
## ground, debris piles, enemies, dens.


# Probe words as probe.glsl writes them.
func _probe_bytes(cell: int, visibility: int, hovered: int, hovered_hp: float, agent_seed: int) -> PackedByteArray:
	var words: PackedInt32Array = PackedInt32Array()
	words.resize(ProbeResult.WORDS)
	words[0] = -1
	words[1] = cell
	words[2] = visibility
	words[3] = hovered + 1 if hovered >= 0 else 0
	var bytes: PackedByteArray = words.to_byte_array()
	if hovered >= 0:
		bytes.encode_float(16, 40.5) # x
		bytes.encode_float(20, 12.0) # y
		bytes.encode_float(32, hovered_hp)
		bytes.encode_u32(36, EnemyCatalog.MULTIPIXEL)
		bytes.encode_u32(40, agent_seed)
		bytes.encode_u32(44, 7) # Variant slot.
	return bytes


func test_a_pile_under_the_cursor_reads_its_units() -> void:
	var cell: int = PixelMaterial.RUBBLE | (37 << 8)
	var result: ProbeResult = ProbeResult.decode(_probe_bytes(cell, ProbeResult.VIS_SEEN, -1, 0.0, 0), Vector2(3, 4))
	assert_eq(result.material, PixelMaterial.RUBBLE)
	assert_eq(result.pile_units(), 37)
	assert_null(result.hovered)
	var text: Dictionary = WorldText.ground(result)
	assert_eq(text["title"], "Rubble")
	assert_eq(text["lines"], PackedStringArray(["Pile of 37 rubble"]))
	assert_eq(text["status"], "", "in sight")


func test_ground_out_of_sight_and_unexplored() -> void:
	var stone: ProbeResult = ProbeResult.decode(_probe_bytes(PixelMaterial.STONE, ProbeResult.VIS_EXPLORED, -1, 0.0, 0),
		Vector2.ZERO)
	assert_eq(stone.pile_units(), 0, "stone is no pile")
	assert_eq(WorldText.ground(stone)["status"], "Out of sight: as last seen")
	var unknown: ProbeResult = ProbeResult.decode(_probe_bytes(PixelMaterial.WATER, 0, -1, 0.0, 0), Vector2.ZERO)
	assert_eq(WorldText.ground(unknown)["title"], "Unexplored", "fog hides what is there")
	var empty: ProbeResult = ProbeResult.decode(_probe_bytes(PixelMaterial.EMPTY, ProbeResult.VIS_SEEN, -1, 0.0, 0),
		Vector2.ZERO)
	assert_eq(WorldText.ground(empty)["title"], "Ground")


func test_rock_names_its_hardness_and_hit_points() -> void:
	var expected: Dictionary[int, Array] = {
		PixelMaterial.HARD_STONE: ["Stone", "4 HP a pixel"],
		PixelMaterial.HARD_DIRT: ["Soft dirt", "2 HP a pixel"],
		PixelMaterial.HARD_ROCK: ["Hard rock", "12 HP a pixel"],
	}
	for hardness: int in expected:
		var cell: int = PixelMaterial.STONE | (hardness << PixelMaterial.HARDNESS_SHIFT) | (9 << 8)
		var result: ProbeResult = ProbeResult.decode(_probe_bytes(cell, ProbeResult.VIS_SEEN, -1, 0.0, 0), Vector2.ZERO)
		assert_eq(result.hardness, hardness)
		var text: Dictionary = WorldText.ground(result)
		assert_eq(text["title"], expected[hardness][0])
		assert_eq(text["lines"], PackedStringArray([expected[hardness][1]]))
	var ore: ProbeResult = ProbeResult.decode(_probe_bytes(PixelMaterial.ORE, ProbeResult.VIS_SEEN, -1, 0.0, 0), Vector2.ZERO)
	assert_eq(WorldText.ground(ore)["title"], "Ore")
	assert_eq(WorldText.ground(ore)["lines"], PackedStringArray(["8 HP a pixel"]))


func test_marked_rock_above_every_turret_says_so() -> void:
	var bytes: PackedByteArray = _probe_bytes(PixelMaterial.STONE, ProbeResult.VIS_SEEN, -1, 0.0, 0)
	assert_eq(WorldText.ground(ProbeResult.decode(bytes, Vector2.ZERO))["status"], "", "in reach, or not marked")
	bytes.encode_u32(ProbeResult.TOO_HIGH_AT * 4, 1)
	var text: Dictionary = WorldText.ground(ProbeResult.decode(bytes, Vector2.ZERO))
	assert_eq(text["status"], "Too high for the turrets in range")
	assert_eq(text["severity"], BuildingInfo.Severity.WARNING)


func test_a_hovered_enemy_decodes_with_its_variant_slot() -> void:
	var result: ProbeResult = ProbeResult.decode(_probe_bytes(0, ProbeResult.VIS_SEEN, 1234, 5.5, 99), Vector2.ZERO)
	assert_not_null(result.hovered)
	assert_eq(result.hovered.index, 1234)
	assert_eq(result.hovered.position, Vector2(40.5, 12.0))
	assert_almost_eq(result.hovered.hp, 5.5, 0.001)
	assert_eq(result.hovered.agent_seed, 99)
	assert_eq(result.hovered.variant_slot, 7)
	assert_null(result.followed, "nothing followed")


func test_statuses_decode_for_hovered_and_followed_enemies() -> void:
	var bytes: PackedByteArray = _probe_bytes(0, ProbeResult.VIS_SEEN, 5, 2.0, 1)
	bytes.encode_u32(48, (1 << StatusCatalog.WET) | (1 << StatusCatalog.FROZEN)) # Hovered status bits.
	bytes.encode_u32(ProbeResult.FOLLOWED_AT * 4, 9 + 1)
	bytes.encode_u32((ProbeResult.FOLLOWED_AT + 9) * 4, 1 << StatusCatalog.POISONED)
	var result: ProbeResult = ProbeResult.decode(bytes, Vector2.ZERO)
	assert_true(result.hovered.has_status(StatusCatalog.WET))
	assert_true(result.hovered.has_status(StatusCatalog.FROZEN))
	assert_false(result.hovered.has_status(StatusCatalog.BURNING))
	assert_eq(result.followed.index, 9)
	assert_eq(result.followed.statuses, 1 << StatusCatalog.POISONED)


func test_enemy_text_names_its_statuses() -> void:
	var variant: EnemyVariant = EnemyVariant.new(EnemyCatalog.SWARM)
	var bits: int = (1 << StatusCatalog.BURNING) | (1 << StatusCatalog.WET)
	assert_eq(WorldText.enemy(variant, 1.0, 1.0, true, bits)["status"], "Wet · Burning", "in id order")
	assert_eq(WorldText.enemy(variant, 1.0, 1.0)["status"], "", "no statuses, no line")
	assert_eq(StatusCatalog.names_of(0), PackedStringArray())
	assert_eq(StatusCatalog.COLORS.size(), StatusCatalog.count())
	assert_eq(StatusCatalog.DESCRIPTIONS.size(), StatusCatalog.count())


func test_enemy_text_names_it_and_what_hurts_it() -> void:
	var variant: EnemyVariant = EnemyVariant.new(EnemyCatalog.MULTIPIXEL)
	variant.level = 4
	variant.element = ElementCatalog.NAMES.find("Frost")
	variant.affixes = EnemyVariant.FAST
	var text: Dictionary = WorldText.enemy(variant, 2.0, 3.0)
	assert_eq(text["title"], "Fast Frost Multipixel · Lv 4")
	var lines: PackedStringArray = text["lines"]
	assert_eq(lines[0], "HP 3 / %s" % String.num(variant.max_hp(2.0), 1).trim_suffix(".0"))
	assert_true(lines[lines.size() - 1].begins_with("Resists") or lines[lines.size() - 1].begins_with("Weak"),
		"frost changes what hurts it")
	assert_eq(WorldText.enemy(variant, 2.0, 0.0, false)["status"], "Killed")


func test_a_horde_stack_decodes_with_its_count_wound_and_ground() -> void:
	var bytes: PackedByteArray = _probe_bytes(0, ProbeResult.VIS_SEEN, -1, 0.0, 0)
	assert_null(ProbeResult.decode(bytes, Vector2.ZERO).stack, "no stack word, no stack")
	bytes.encode_u32(ProbeResult.STACK_AT * 4, HordeLayer.make_stack(37, HordeLayer.KIND_PLAIN, HordeLayer.WOUND_STEPS >> 2))
	bytes.encode_u32((ProbeResult.STACK_AT + 1) * 4, 300 | (512 << 16))
	bytes.encode_u32((ProbeResult.STACK_AT + 2) * 4, 1 << StatusCatalog.CHILLED)
	var stack: ProbeResult.Stack = ProbeResult.decode(bytes, Vector2.ZERO).stack
	assert_not_null(stack)
	assert_eq(stack.count, 37)
	assert_eq(stack.kind, HordeLayer.KIND_PLAIN)
	assert_almost_eq(stack.wound, 0.25, 0.001)
	assert_eq(stack.pixel, Vector2i(300, 512))
	assert_eq(stack.statuses, 1 << StatusCatalog.CHILLED)


func test_stack_text_counts_the_stack() -> void:
	var variant: EnemyVariant = EnemyVariant.new(EnemyCatalog.SWARM)
	variant.level = 3
	var text: Dictionary = WorldText.stack(variant, 2.0, 37, 0.5, 1 << StatusCatalog.WET)
	assert_eq(text["title"], "Swarm ×37 · Lv 3")
	assert_eq(text["status"], "Wet")
	var lines: PackedStringArray = text["lines"]
	assert_eq(lines[0], "HP 2 each · 73 in the stack", "36 whole and half of the top one")
	assert_eq(lines[1], "Top one at 1 / 2")
	assert_eq(WorldText.stack(null, 1.0, 5, 0.0)["title"], "Enemies ×5")


func test_swarm_goes_to_the_horde_plain_or_with_an_element() -> void:
	assert_true(GpuWorld.routes_to_horde(EnemyVariant.new(EnemyCatalog.SWARM)))
	assert_false(GpuWorld.routes_to_horde(EnemyVariant.new(EnemyCatalog.MULTIPIXEL)), "bigger than a pixel")
	var frost: EnemyVariant = EnemyVariant.new(EnemyCatalog.SWARM)
	frost.element = ElementCatalog.FROST
	assert_true(GpuWorld.routes_to_horde(frost), "element walkers are horde kinds")
	assert_eq(HordeLayer.kind_for(frost), ElementCatalog.FROST, "an element kind is its element id")
	var frost_flyer: EnemyVariant = EnemyVariant.new(EnemyCatalog.FLYER)
	frost_flyer.element = ElementCatalog.FROST
	assert_false(GpuWorld.routes_to_horde(frost_flyer), "element flyers stay agents")
	var flyer: EnemyVariant = EnemyVariant.new(EnemyCatalog.FLYER)
	assert_true(GpuWorld.routes_to_horde(flyer), "plain flyers are a horde kind")
	assert_eq(HordeLayer.kind_for(flyer), HordeLayer.KIND_FLYER)
	var digger: EnemyVariant = EnemyVariant.new(EnemyCatalog.DIGGER)
	assert_true(GpuWorld.routes_to_horde(digger), "plain diggers are a horde kind")
	assert_eq(HordeLayer.kind_for(digger), HordeLayer.KIND_DIGGER)
	var frost_digger: EnemyVariant = EnemyVariant.new(EnemyCatalog.DIGGER)
	frost_digger.element = ElementCatalog.FROST
	assert_false(GpuWorld.routes_to_horde(frost_digger), "element diggers stay agents")
	var big_digger: EnemyVariant = EnemyVariant.new(EnemyCatalog.DIGGER)
	big_digger.size = 5
	assert_false(GpuWorld.routes_to_horde(big_digger), "a grown digger stays an agent")
	var fast: EnemyVariant = EnemyVariant.new(EnemyCatalog.SWARM)
	fast.affixes = EnemyVariant.FAST
	assert_false(GpuWorld.routes_to_horde(fast), "affixes stay agents")
	var still: EnemyVariant = EnemyVariant.new(EnemyCatalog.SWARM)
	still.still = true
	assert_false(GpuWorld.routes_to_horde(still), "a still test target stays an agent")
	var big: EnemyVariant = EnemyVariant.new(EnemyCatalog.SWARM)
	big.size = 3
	assert_false(GpuWorld.routes_to_horde(big), "a 3 px swarm is multipixel")
	assert_false(GpuWorld.routes_to_horde(null))


func test_element_kinds_hold_fewer_per_pixel_and_carry_their_color() -> void:
	assert_eq(HordeLayer.cap_of(HordeLayer.KIND_PLAIN), 255)
	assert_eq(HordeLayer.cap_of(ElementCatalog.FIRE), 32)
	assert_eq(HordeLayer.cap_of(HordeLayer.KIND_DIGGER), 16)
	assert_eq(HordeLayer.cap_of(HordeLayer.KIND_FLYER), 64)
	var fire: EnemyVariant = EnemyVariant.new(EnemyCatalog.SWARM)
	fire.element = ElementCatalog.FIRE
	var bytes: PackedByteArray = HordeLayer.kind_bytes(fire, 1.0)
	assert_eq(bytes.size(), HordeLayer.KIND_BYTES)
	assert_eq(bytes.decode_u32(40), 32, "cap")
	var packed: int = bytes.decode_u32(44)
	assert_eq(packed & 0xFF, HordeLayer.kind_color(ElementCatalog.FIRE).r8, "red in the low byte (unpackUnorm4x8)")
	assert_eq((packed >> 8) & 0xFF, HordeLayer.kind_color(ElementCatalog.FIRE).g8)


func test_kinds_spawn_in_their_layer() -> void:
	assert_eq(HordeLayer.spawn_layer(HordeLayer.KIND_PLAIN), HordeLayer.LAYER_GROUND)
	assert_eq(HordeLayer.spawn_layer(ElementCatalog.FROST), HordeLayer.LAYER_GROUND, "element walkers walk")
	assert_eq(HordeLayer.spawn_layer(HordeLayer.KIND_FLYER), HordeLayer.LAYER_AIR)
	assert_eq(HordeLayer.spawn_layer(HordeLayer.KIND_DIGGER), HordeLayer.LAYER_UNDER, "diggers start hidden")
	# 64 px: 4 bins a side, counts + fronts, per layer.
	assert_eq(HordeLayer.bin_words(64), 4 * 4 * 2 * HordeLayer.LAYERS)


func test_spawn_rings_widen_for_big_batches() -> void:
	assert_eq(HordeLayer.ring_radius(3.0, 5.0, 10, 255), 8.0, "a small batch: the least width")
	var wide: float = HordeLayer.ring_radius(3.0, 5.0, 100000, 255)
	assert_gt(wide, 8.0, "a big batch spreads out")
	var area: float = PI * (wide * wide - 9.0)
	assert_almost_eq(area * 255 * 0.5, 100000.0, 1.0, "about half full")


func test_rings_of_two_kinds_at_one_spot_become_bands() -> void:
	var at: Vector2 = Vector2(100, 100)
	var plain: HordeLayer.SpawnRing = HordeLayer.SpawnRing.new(at, 10.0, 5.0, 600, HordeLayer.KIND_PLAIN, 5.0)
	var acid: HordeLayer.SpawnRing = HordeLayer.SpawnRing.new(at, 10.0, 5.0, 300, ElementCatalog.ACID, 5.0)
	var elsewhere: HordeLayer.SpawnRing = HordeLayer.SpawnRing.new(Vector2(300, 100), 10.0, 5.0, 300, ElementCatalog.ACID, 5.0)
	var rings: Array[HordeLayer.SpawnRing] = [plain, acid, elsewhere]
	HordeLayer.band(rings, 255)
	assert_eq(plain.inner, 5.0, "the first ring keeps its place")
	assert_eq(acid.inner, 10.0, "the next kind starts where the first ends")
	assert_gte(acid.radius, 15.0, "at least its least width")
	assert_gte(PI * (acid.radius * acid.radius - 100.0) * 32 * 0.5, 299.0, "room for its count at half its cap")
	assert_eq(elsewhere.inner, 5.0, "a ring at another spot is left alone")


func test_damage_taken_lists_only_what_differs() -> void:
	assert_eq(WorldText.damage_taken(Vector4.ONE), "")
	assert_eq(WorldText.damage_taken(Vector4(1.0, 0.5, 1.5, 1.0)), "Resists railguns ×0.5 · weak to mortars ×1.5")
	assert_eq(WorldText.damage_taken(Vector4(1.5, 1.0, 1.0, 1.0)), "Weak to guns ×1.5")


func test_den_text_by_state() -> void:
	assert_eq(WorldText.den(DenDirector.State.ASLEEP, 300, "Swarm")["status"], "Asleep: about 300 enemies inside")
	assert_eq(WorldText.den(DenDirector.State.POURING, 120, "Swarm")["status"], "Pouring out: 120 enemies left")
	var empty: Dictionary = WorldText.den(DenDirector.State.EMPTY, 0, "Swarm")
	assert_eq(empty["status"], "Empty")
	assert_eq(empty["severity"], BuildingInfo.Severity.OK, "an empty den is no threat")


func test_dens_are_found_by_position_and_know_their_horde() -> void:
	var dens: DenDirector = autofree(DenDirector.new())
	dens.start(42)
	var placed: Dictionary[int, Vector2] = {DenDirector.FIRST_SLOT: Vector2(100, 100)}
	dens.report(0, placed)
	assert_eq(dens.den_at(Vector2(104, 100)), 0, "inside its body")
	assert_eq(dens.den_at(Vector2(130, 100)), -1, "well off it")
	assert_gt(dens.expected_horde(0), 0, "a sleeping den shows the horde it would pour out")
	assert_ne(dens.kinds_in(0), "")


func test_black_ground_names_only_what_was_seen() -> void:
	var never: ProbeResult = ProbeResult.decode(_probe_bytes(PixelMaterial.WATER, 0, -1, 0.0, 0), Vector2.ZERO)
	assert_eq(WorldText.ground(never, true), WorldText.undiscovered())
	assert_eq(WorldText.ground(null, true), WorldText.undiscovered())
	var before: ProbeResult = ProbeResult.decode(
		_probe_bytes(PixelMaterial.STONE, ProbeResult.VIS_REMEMBERED, -1, 0.0, 0), Vector2.ZERO)
	assert_eq(WorldText.ground(before, true)["status"], "Out of sight: as last seen")
	assert_eq(WorldText.ground(before)["title"], "Unexplored", "unchanged on the known map")
