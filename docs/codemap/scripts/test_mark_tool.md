# test_mark_tool

`test/unit/test_mark_tool.gd` · extends `GutTest`

Mark tool: which cells a drag covers (the GPU marks the stone and ore in them).

## Methods

- `test_a_drag_covers_every_cell_it_touches() -> void`
- `test_direction_does_not_matter() -> void`
- `test_a_click_marks_one_cell() -> void`
- `test_cells_are_clipped_to_the_world() -> void`

## Uses

[BuildController](BuildController.md)
