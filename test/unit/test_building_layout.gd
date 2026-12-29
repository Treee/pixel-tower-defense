extends GutTest

var layout: BuildingLayout


func before_each() -> void:
	layout = BuildingLayout.new(Vector2(64, 64), 7.0)


func test_add_returns_increasing_slots() -> void:
	assert_eq(layout.add(Vector2(80, 64), 0), 0)
	assert_eq(layout.add(Vector2(90, 64), 1), 1)
	assert_eq(layout.kind_of(1), 1)


func test_removed_slot_is_reused() -> void:
	layout.add(Vector2(80, 64), 0)
	layout.add(Vector2(90, 64), 0)
	layout.remove(0)
	assert_false(layout.has(0))
	assert_eq(layout.add(Vector2(70, 80), 2), 0)
	assert_eq(layout.position_of(0), Vector2(70, 80))
	assert_eq(layout.slots(), [0, 1] as Array[int])


func test_every_freed_slot_is_reused_before_a_new_one() -> void:
	for i: int in 5:
		layout.add(Vector2(100 + i * 10, 64), 0)
	for slot: int in [3, 0, 2]:
		layout.remove(slot)
	assert_eq(layout.count(), 2)
	assert_eq(layout.slots(), [1, 4] as Array[int])
	var reused: Array[int] = []
	for i: int in 3:
		reused.append(layout.add(Vector2(100 + i * 10, 90), 1))
	assert_eq(reused, [2, 0, 3] as Array[int], "the last freed comes first")
	assert_eq(layout.add(Vector2(200, 90), 1), 5, "then a new slot")
	assert_eq(layout.count(), 6)


func test_can_place_respects_core_and_spacing() -> void:
	layout.add(Vector2(80, 64), 0)
	assert_true(layout.can_place(Vector2(80, 70)), "far enough from the other building")
	assert_false(layout.can_place(Vector2(82, 64)), "too close to a building")
	assert_false(layout.can_place(Vector2(66, 64)), "too close to the core")
	assert_true(layout.can_place(Vector2(64, 10)), "no build area: far away is fine")


func test_bodies_need_a_one_pixel_gap() -> void:
	layout.add(Vector2(80.5, 64.5), 0)
	assert_true(layout.can_place(Vector2(86.5, 64.5)), "side by side with a 1 px gap")
	assert_true(layout.can_place(Vector2(86.5, 70.5)), "diagonal with a 1 px gap")
	assert_false(layout.can_place(Vector2(85.5, 64.5)), "touching bodies")
	assert_false(layout.can_place(Vector2(85.5, 69.5)), "touching corners")
	assert_eq(layout.slot_at(Vector2(82.9, 62.1)), 0, "the 5x5 body is clickable to its edge")
	assert_eq(layout.slot_at(Vector2(83.1, 64.5)), BuildingLayout.NO_BUILDING)


func test_can_place_ignores_given_slots() -> void:
	var slot: int = layout.add(Vector2(80, 64), 0)
	assert_true(layout.can_place(Vector2(81, 64), [slot] as Array[int]))


func test_group_move_checks_others_but_not_itself() -> void:
	var a: int = layout.add(Vector2(80, 64), 0)
	var b: int = layout.add(Vector2(84, 64), 0)
	layout.add(Vector2(80, 76), 0)
	var group: Array[int] = [a, b]
	assert_true(layout.can_move(group, Vector2(0, -6)), "group moves onto its own old spots")
	assert_false(layout.can_move(group, Vector2(0, 10)), "lands next to the third turret")


func test_slot_at_and_rect_selection() -> void:
	var a: int = layout.add(Vector2(80.5, 64.5), 0)
	var b: int = layout.add(Vector2(90.5, 64.5), 0)
	assert_eq(layout.slot_at(Vector2(81.2, 63.6)), a)
	assert_eq(layout.slot_at(Vector2(85, 64)), BuildingLayout.NO_BUILDING)
	assert_eq(layout.slots_in_rect(Rect2(Vector2(95, 70), Vector2(-20, -10))), [a, b] as Array[int])
	layout.remove(a)
	assert_eq(layout.slot_at(Vector2(80.5, 64.5)), BuildingLayout.NO_BUILDING)


func test_blueprint_is_built_once_its_cost_arrives() -> void:
	var slot: int = layout.add(Vector2(80, 64), 0, 3)
	assert_false(layout.is_built(slot))
	assert_eq(layout.remaining(slot), 3)
	assert_false(layout.add_progress(slot, 2))
	assert_true(layout.add_progress(slot, 1), "the last packet finishes it")
	assert_true(layout.is_built(slot))
	assert_false(layout.add_progress(slot, 1), "a built building takes no more")
	assert_eq(layout.progress_of(slot), 3)


func test_reused_slot_starts_as_a_fresh_blueprint() -> void:
	var slot: int = layout.add(Vector2(80, 64), 0, 2)
	layout.add_progress(slot, 2)
	layout.remove(slot)
	assert_eq(layout.add(Vector2(90, 64), 1, 5), slot)
	assert_false(layout.is_built(slot))
	assert_eq(layout.remaining(slot), 5)


# The spatial grid (2026-12-15) must follow moves and removals.
func test_spacing_and_lookups_follow_moves_and_removals() -> void:
	var layout: BuildingLayout = BuildingLayout.new()
	var slot: int = layout.add(Vector2(20.5, 20.5), BuildingCatalog.GUN)
	assert_false(layout.can_place(Vector2(23.5, 20.5)), "too close")
	assert_eq(layout.slot_at(Vector2(22, 21)), slot)
	layout.move(slot, Vector2(60.5, 60.5))
	assert_true(layout.can_place(Vector2(23.5, 20.5)), "free once it moved away")
	assert_eq(layout.slot_at(Vector2(20.5, 20.5)), BuildingLayout.NO_BUILDING)
	assert_eq(layout.slot_at(Vector2(61, 59)), slot, "found where it moved to (another bucket)")
	assert_false(layout.can_place(Vector2(56.5, 60.5)))
	layout.remove(slot)
	assert_true(layout.can_place(Vector2(56.5, 60.5)), "free once removed")
	# Across a bucket edge (8 px): a building at 15.9 still blocks a spot at 18.
	layout.add(Vector2(15.9, 4.0), BuildingCatalog.GUN)
	assert_false(layout.can_place(Vector2(18.0, 4.0)))


func test_rock_mask_covers_the_whole_body() -> void:
	var size: int = 32
	var terrain: PackedByteArray = PackedByteArray()
	terrain.resize(size * size * 4) # All empty ground.
	var masks: WorldMasks = WorldMasks.from_terrain(terrain, size)
	assert_true(masks.is_ready())
	assert_false(masks.has(Vector2(10.5, 10.5), WorldMasks.BODY_ON_ROCK), "open ground")
	terrain[(12 * size + 12) * 4] = PixelMaterial.STONE # The body's corner pixel.
	terrain[(20 * size + 20) * 4] = PixelMaterial.WATER
	masks = WorldMasks.from_terrain(terrain, size)
	assert_true(masks.has(Vector2(10.5, 10.5), WorldMasks.BODY_ON_ROCK), "one rock pixel under the body")
	assert_false(masks.has(Vector2(4.5, 4.5), WorldMasks.BODY_ON_ROCK), "elsewhere is fine")
	assert_false(masks.has(Vector2(20.5, 20.5), WorldMasks.BODY_ON_ROCK), "water isn't rock")
	assert_true(masks.has(Vector2(1.5, 1.5), WorldMasks.BODY_ON_ROCK), "the body off the map")
	assert_true(masks.has(Vector2(-3, 5), WorldMasks.BODY_ON_ROCK), "off the map entirely")


func test_spacing_mask_agrees_with_the_slow_check() -> void:
	var plain: BuildingLayout = BuildingLayout.new(Vector2(32, 32), 0.0)
	var masked: BuildingLayout = BuildingLayout.new(Vector2(32, 32), 0.0)
	var a: int = plain.add(Vector2(20.5, 20.5), BuildingCatalog.GUN)
	masked.add(Vector2(20.5, 20.5), BuildingCatalog.GUN)
	masked.enable_mask(64) # Stamps what already stands.
	var b: int = plain.add(Vector2(40.0, 41.3), BuildingCatalog.GUN) # Off a pixel center.
	masked.add(Vector2(40.0, 41.3), BuildingCatalog.GUN)
	plain.move(a, Vector2(10.5, 50.5))
	masked.move(a, Vector2(10.5, 50.5))
	plain.remove(b)
	masked.remove(b)
	masked.add(Vector2(44.5, 12.5), BuildingCatalog.GUN)
	plain.add(Vector2(44.5, 12.5), BuildingCatalog.GUN)
	for y: int in 64:
		for x: int in 64:
			var at: Vector2 = Vector2(x + 0.5, y + 0.5)
			if plain.can_place(at) != masked.can_place(at):
				fail_test("mask and slow check differ at %s" % at)
				return
	assert_false(masked.can_place(Vector2(15.5, 50.5)), "5 px from the moved one")
	assert_true(masked.can_place(Vector2(16.5, 50.5)), "6 px is enough")
	assert_true(masked.can_place(Vector2(40.5, 41.5)), "free where the removed one stood")


func test_full_layout_refuses_new_buildings_until_a_slot_frees() -> void:
	layout.max_slots = 2
	layout.add(Vector2(80, 64), 0)
	layout.add(Vector2(90, 64), 0)
	assert_true(layout.is_full())
	assert_false(layout.can_place(Vector2(100, 64)), "no slot left")
	assert_eq(layout.add(Vector2(100, 64), 0), BuildingLayout.NO_BUILDING)
	assert_true(layout.can_place(Vector2(100, 64), [0] as Array[int]), "moving needs no new slot")
	layout.remove(0)
	assert_false(layout.is_full())
	assert_eq(layout.add(Vector2(100, 64), 0), 0, "the freed slot is reused")


func test_no_limit_by_default() -> void:
	for i: int in 50:
		layout.add(Vector2(200 + i * 10, 64), 0)
	assert_false(layout.is_full())


func test_slots_in_rect_finds_the_same_as_a_scan_lowest_first() -> void:
	for i: int in 60:
		layout.add(Vector2(10 + (i * 37) % 200, 10 + (i * 53) % 200) + Vector2(0.5, 0.5), 0)
	for rect: Rect2 in [Rect2(0, 0, 60, 60), Rect2(100, 30, 25, 140), Rect2(200, 200, -80, -50), Rect2(-500, -500, 2000, 2000)]:
		var expected: Array[int] = []
		for slot: int in layout.slots():
			if rect.abs().has_point(layout.position_of(slot)):
				expected.append(slot)
		assert_eq(layout.slots_in_rect(rect), expected, "rect %s" % rect)
