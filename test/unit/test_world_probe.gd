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
		bytes.encode_u32(36, EnemyCatalog.MEDIUM)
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


func test_a_hovered_enemy_decodes_with_its_variant_slot() -> void:
	var result: ProbeResult = ProbeResult.decode(_probe_bytes(0, ProbeResult.VIS_SEEN, 1234, 5.5, 99), Vector2.ZERO)
	assert_not_null(result.hovered)
	assert_eq(result.hovered.index, 1234)
	assert_eq(result.hovered.position, Vector2(40.5, 12.0))
	assert_almost_eq(result.hovered.hp, 5.5, 0.001)
	assert_eq(result.hovered.agent_seed, 99)
	assert_eq(result.hovered.variant_slot, 7)
	assert_null(result.followed, "nothing followed")


func test_enemy_text_names_it_and_what_hurts_it() -> void:
	var variant: EnemyVariant = EnemyVariant.new(EnemyCatalog.MEDIUM)
	variant.level = 4
	variant.element = ElementCatalog.NAMES.find("Frost")
	variant.affixes = EnemyVariant.FAST
	var text: Dictionary = WorldText.enemy(variant, 2.0, 3.0)
	assert_eq(text["title"], "Fast Frost Medium · Lv 4")
	var lines: PackedStringArray = text["lines"]
	assert_eq(lines[0], "HP 3 / %s" % String.num(variant.max_hp(2.0), 1).trim_suffix(".0"))
	assert_true(lines[lines.size() - 1].begins_with("Resists") or lines[lines.size() - 1].begins_with("Weak"),
		"frost changes what hurts it")
	assert_eq(WorldText.enemy(variant, 2.0, 0.0, false)["status"], "Killed")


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
