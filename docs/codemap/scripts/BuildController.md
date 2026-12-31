# BuildController

`game/build_controller.gd` · extends `Node2D`

Turns the player's mouse and tool input into buildings and walls. With a building tool picked, left click places a blueprint (the network then builds it) and a drag fills the dragged area with them. With no tool (right click or Esc drops it) the mouse selects buildings: click one, shift-click or shift-drag to add more, or drag a box; drag a selected building to move the whole selection (or Relocate it: it follows the mouse until a click puts it down); with one building selected, a drag from open ground fills the area with copies of it; Sell refunds them. With the Mark tool, a drag marks the stone and ore in a rectangle for turrets to dig, and a right drag clears marks. Holding the right button instead of clicking it only shows the cursor tooltip (CursorTooltip). Draws ghosts (with the link each would get), selection outlines and the drag box; the reach preview (what a turret could hit from here) is drawn by the world. The changes themselves (and the placement rules) go through PlayerActions.

## Signals

- `tool_changed(tool: int)`: The selected tool changed: TOOL_NONE, a BuildingCatalog kind, TOOL_WALL or TOOL_MARK.
- `selection_changed(slots: Array[int], refund: int)`: The selection changed: the selected slots ([Network.CORE] when the core was clicked, empty when nothing is selected); *refund* is what selling them would return.
- `hover_changed(slot: int)`: The building under the mouse changed (with no tool picked): a slot, Network.CORE, or BuildingLayout.NO_BUILDING.
- `placement_changed(preview: Dictionary)`: What placing (or relocating) right now would do, for the cursor tooltip: see `placement_preview()`. Empty when no placement is in progress.
- `preview_changed(at: Vector2, kind: int)`: The building whose reach should be previewed changed: a ghost under the mouse, or the single selected building. *kind* is -1 when there is nothing to preview.
- `ground_clicked(at: Vector2)`: A plain click on open ground with no tool (no building there, no drag): main checks for an enemy under it to open its card.

## Properties

- `@export fill_step: float = 6.0`: Distance between copies in a fill drag.
- `@export max_fill: int = 200`: A fill drag places at most this many blueprints.
- `@export den_show_margin: float = 30.0`: A sleeping den's wake circle shows while a ghost is within its wake radius plus this (world pixels), so the edge is visible before the ghost reaches it.
- `@export wall_interval: float = 0.05`: Seconds between wall paint strokes while the button is held.
- `@export core_click_radius: float = 5.0`: Clicking within this many world pixels of the core's center selects the core.
- `enabled: bool = true`
- `tool: int = TOOL_NONE`
- `slot_tools: Array[int] = TOOL_ORDER.duplicate()`: The tool each number key picks (see set_slot_tools).

## Constants

- `INSPECT_HOLD_MSEC: int = 120`: The right button held this long (real milliseconds) shows the cursor tooltip; let go sooner, it is a click and cancels.
- `TOOL_ORDER: Array[int]`: Every tool, in key and tool-bar order: keys 1–9 and 0 (the refinery) pick the first ten, the rest start on the quickbar's second row (QuickbarLayout).
- `TOOL_ACTIONS: Array[StringName]`: The number-key actions 1-9, 0: each picks the tool in that slot of the quickbar's active row (slot_tools; by default TOOL_ORDER).
- `LINK_NOW_COLOR: Color = Color(0.55, 1.0, 0.6, 0.85)`: Ghost link lines: to a built relay (speeds up building at once), to a blueprint transmitter (once that is built), and to the buildings only a ghost transmitter would speed up.
- `MIN_FILL_DRAG: float = 2.0`: Drags shorter than this (world pixels) from open ground count as a click (deselect), not a fill.
- `DEN_WAKE_COLOR: Color = Color(0.95, 0.7, 1.0, 0.5)`: A sleeping den's wake circle near a ghost (violet, like the den's twinkle), and the same circle when a ghost stands inside it (placing there wakes the den).

Also: `TOOL_NONE: int = -1`, `TOOL_WALL: int = 100`, `TOOL_MARK: int = 101`, `SELECT_COLOR: Color = Color(1.0, 1.0, 1.0, 0.9)`, `INVALID_COLOR: Color = Color(1.0, 0.25, 0.2)`, `LINK_LATER_COLOR: Color = Color(0.55, 1.0, 0.6, 0.6)`, `PICKUP_COLOR: Color = Color(0.7, 0.9, 1.0, 0.6)`, `DEN_WAKES_COLOR: Color = Color(1.0, 0.3, 0.25, 0.85)`, `MARK_COLOR: Color = Color(1.0, 0.62, 0.2)`, `UNMARK_COLOR: Color = Color(0.8, 0.85, 0.9)`

## Enums

- `Drag { NONE, BOX, MOVE, FILL, MARK }`
- `Link { NOW, LATER, NONE }`

## Methods

- `static key_of(index: int) -> int`: The number key of the tool at *index* in TOOL_ORDER (the tenth is 0).
- `static is_inspect_hold(pressed_msec: int) -> bool`: Whether a right button pressed at *pressed_msec* (Time.get_ticks_msec, -1 = not pressed) has been down long enough to count as a hold (show the tooltip) instead of a click (cancel).
- `setup(run_state: RunState, buildings: Buildings, actions: PlayerActions, world_size: int) -> void`: Hands down what the controller needs: the run's wallet, the buildings it shows, the actions it changes them through and the world size.
- `set_dens(positions: Array[Vector2], wake_radius: float) -> void`: The sleeping dens and their wake radius (main, once a second from DenDirector): ghosts near one show its wake circle.
- `set_slot_tools(tools: Array[int]) -> void`: The quickbar's active row (Quickbar.layout_changed): the tool each number key picks, by slot; TOOL_NONE for an empty slot.
- `pipette() -> void`: Pipette: picks the hovered building's tool (nothing under the mouse drops the tool).
- `select_tool(new_tool: int) -> void`: Picks a tool (a BuildingCatalog kind, TOOL_WALL or TOOL_NONE); turrets that aren't unlocked yet are refused.
- `sell_selected() -> void`
- `static den_circles(dens: Array[Vector2], cells: PackedVector2Array, wake_radius: float, margin: float) -> Dictionary[Vector2, bool]`: Which sleeping *dens* to show a wake circle for: those within *wake_radius* + *margin* of any of *cells*, each mapped to whether a cell is inside its wake radius (placing there would wake it).
- `static mark_cells(from: Vector2, to: Vector2, world_size: int) -> Rect2i`: The cells a Mark drag from *from* to *to* (world positions) covers: every cell either end touches and all between, clipped to the world.
- `clear_selection() -> void`
- `narrow_selection(kind: int) -> void`: Keeps only the selected buildings of *kind* (the inspector's group buttons).
- `start_relocate() -> void`: Picks the selection up to relocate it: it follows the mouse (centered on it) until a click puts it down where the move rules allow; Esc or right click cancels.
- `is_relocating() -> bool`
- `debug_place(kind: int, cells: PackedVector2Array) -> PackedVector2Array`: Playtest helper (MCP): buys a `kind` blueprint at each cell with the real placement rules and costs in one call (PlayerActions.build). Keeps the current tool. Returns the cells it refused.
- `refusal(at: Vector2, ignore: Array[int] = [], kind: int = -1) -> String`: Why a building can't go at *at* ("" when it can), ignoring the buildings in *ignore* (the ones being moved): see PlayerActions.refusal.
- `placement_preview() -> Dictionary`: What placing or relocating would do right now, for the cursor tooltip, or {} when nothing is being placed. Placing: kind, count (ghosts), placeable (how many would be bought, in order, until the rubble runs out), vent_gas (an extractor: the gas under it, or VentSpot.NONE) with rubble_rate (what it would make a second), cost (their rubble), budget (rubble held), price (rubble for the next one), power (build power the network delivers afterwards), reasons (why the others are refused, with counts). Relocating: move true, count, kind (-1 when mixed), valid, reasons. Moves are free.

## Private methods

`_input`, `_unhandled_input`, `_can_cancel`, `_process`, `_draw`, `_draw_placements`, `_draw_aura`, `_draw_pickups`, `_plan_links`, `_draw_selection`, `_draw_den_circles`, `_draw_ghost`, `_draw_outline`, `_begin_drag`, `_end_drag`, `_begin_mark`, `_begin_fill`, `_place_fill`, `_placeable`, `_fill_cells`, `_update_preview`, `_move_offset`, `_set_selection`, `_move_preview`, `_wakes_den`, `_reason_lines`, `_update_hover`, `_can_move`, `_mouse_world`, `_mouse_cell_center`, `_ghost_cell`

## In scenes and resources

- `game/main.tscn` node `BuildController` (Node2D)

## Uses

[BuildingCatalog](BuildingCatalog.md), [BuildingLayout](BuildingLayout.md), [Buildings](Buildings.md), [ElementCatalog](ElementCatalog.md), [FrameCosts](FrameCosts.md), [Network](Network.md), [PlayerActions](PlayerActions.md), [ResourceCatalog](ResourceCatalog.md), [RunState](RunState.md), [VentSpot](VentSpot.md)

## Used by

[CursorTooltip](CursorTooltip.md), [Hud](Hud.md), [Main](Main.md), [Quickbar](Quickbar.md), [QuickbarLayout](QuickbarLayout.md), [UiContent](UiContent.md), [UiIcons](UiIcons.md), [unit_scale](unit_scale.md)

## Tested by

[test_floating_hud](test_floating_hud.md), [test_inspect_hold](test_inspect_hold.md), [test_inspector](test_inspector.md), [test_management](test_management.md), [test_mark_tool](test_mark_tool.md), [test_overlays](test_overlays.md), [test_pause_menu_scenarios](test_pause_menu_scenarios.md), [test_phase5](test_phase5.md), [test_ui_foundation](test_ui_foundation.md), [test_upgrades](test_upgrades.md)
