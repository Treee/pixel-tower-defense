class_name OverlayLayer
extends RefCounted
## One map overlay (DESIGN.md "Overlays", user 2026-12-23): a data source and how it is drawn.
## A **field** is a picture with one pixel per cell (field() returns it, MapOverlays stretches it
## over the world); **marks** are drawn straight onto the overlay node (draw_marks: circles,
## lines, arrows). A layer can do both. Subclasses fill in the parts they use; MapOverlays shows
## the active one and the overlay drawer lists them with their legend.
## A field that takes long to build is built on a worker thread (start_build): field() returns
## null then, and MapOverlays takes the picture from built_field() in a later frame.

## Short unique name, kept in the preferences.
var id: StringName = &""
## The name in the overlay drawer.
var title: String = ""
## One line under the legend: what the layer shows.
var hint: String = ""
## Developer layers show only with Main.dev_tools(), in their own section of the drawer.
var dev: bool = false
## World pixels per field pixel (each side); 0 for a layer without a field.
var cell: float = 0.0
## How often (real seconds) the field is read again and the marks redrawn while the layer is
## shown.
var refresh_seconds: float = 1.0
## Multiplied over the field picture (its alpha too).
var tint: Color = Color.WHITE
## Marks that move by themselves (a flash, flow): redrawn every frame while shown.
var animated: bool = false
## The legend for a field: low to high along this gradient, labelled by legend_low and
## legend_high. Null: no ramp.
var ramp: Gradient
var legend_low: String = ""
var legend_high: String = ""
## The legend for marks: one row each, [{color: Color, text: String}], or with picture: Texture2D
## in place of color for a pattern.
var keys: Array[Dictionary] = []

## The running or finished worker task (-1: none), and the array it puts its result in.
var _task: int = -1
var _result: Array = []
## The task's result is out of date: built_field() throws it away.
var _dropped: bool = false


func _notification(what: int) -> void:
	# Every pool task has to be waited for once, or it is never freed.
	if what == NOTIFICATION_PREDELETE and _task != -1:
		WorkerThreadPool.wait_for_task_completion(_task)


## Takes its colors from [param _palette] (ramp and keys) and drops what it drew in the old ones.
## Called with the standard preset when a layer is made, and by MapOverlays when the player picks
## another.
func use_palette(_palette: OverlayPalette) -> void:
	pass


## The field as a picture (one pixel per cell, from the world's top left), or null when the
## layer has none, it hasn't changed since the last call, or a worker is building it now.
func field() -> Image:
	return null


## The picture a worker finished since the last call, or null. [param wait]: blocks until the
## running build is done (for tests).
func built_field(wait: bool = false) -> Image:
	if _task == -1 or not (wait or WorkerThreadPool.is_task_completed(_task)):
		return null
	WorkerThreadPool.wait_for_task_completion(_task) # Done already unless wait; frees the task.
	_task = -1
	var result: Array = _result
	_result = []
	return null if _dropped or result.is_empty() else _take_build(result[0])


## Runs [param work] on a worker thread; what it returns goes to _take_build() on the main
## thread. False (and nothing started) while an earlier build still runs. [param work] must be a
## static function with everything it reads bound to it: never nodes or the layer itself.
func start_build(work: Callable) -> bool:
	if _task != -1:
		if not WorkerThreadPool.is_task_completed(_task):
			return false
		WorkerThreadPool.wait_for_task_completion(_task) # An old picture nobody took.
	_dropped = false
	_result = []
	_task = WorkerThreadPool.add_task(_run_build.bind(work, _result), false, "Map overlay")
	return true


## Marks a build that is still running or was never taken as out of date.
func drop_build() -> void:
	_dropped = true


static func _run_build(work: Callable, result: Array) -> void:
	result.append(work.call())


# Keeps what the worker built and returns its picture (main thread).
func _take_build(_built: Variant) -> Image:
	return null


## Draws the layer's marks onto [param canvas] (world pixels).
func draw_marks(_canvas: CanvasItem) -> void:
	pass


## One short line for the cursor tooltip: what the layer holds at [param at] (a world position),
## such as "Firepower: 42 DPS". "" when it has nothing to say there. Asked only while the layer
## is shown, so it may read what field() last built.
func value_at(_at: Vector2) -> String:
	return ""


## The index of the cell holding [param at] on a [param size]² grid of [param cell_px] cells,
## row by row; -1 off the grid.
static func cell_index(at: Vector2, cell_px: float, size: int) -> int:
	var x: int = floori(at.x / cell_px)
	var y: int = floori(at.y / cell_px)
	if x < 0 or y < 0 or x >= size or y >= size:
		return -1
	return y * size + x


## Called when the layer is shown (on true) or hidden (on false).
func shown(_on: bool) -> void:
	pass
