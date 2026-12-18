extends GutTest
## Mark tool: which cells a drag covers (the GPU marks the stone and ore in them).


func test_a_drag_covers_every_cell_it_touches() -> void:
	var cells: Rect2i = BuildController.mark_cells(Vector2(10.2, 20.7), Vector2(13.9, 22.1), 512)
	assert_eq(cells, Rect2i(10, 20, 4, 3))


func test_direction_does_not_matter() -> void:
	assert_eq(BuildController.mark_cells(Vector2(13.9, 22.1), Vector2(10.2, 20.7), 512),
		BuildController.mark_cells(Vector2(10.2, 20.7), Vector2(13.9, 22.1), 512))


func test_a_click_marks_one_cell() -> void:
	assert_eq(BuildController.mark_cells(Vector2(5.5, 5.5), Vector2(5.5, 5.5), 512), Rect2i(5, 5, 1, 1))


func test_cells_are_clipped_to_the_world() -> void:
	assert_eq(BuildController.mark_cells(Vector2(-4.0, 500.0), Vector2(3.5, 520.0), 512), Rect2i(0, 500, 4, 12))
