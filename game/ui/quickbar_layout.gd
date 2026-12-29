class_name QuickbarLayout
extends RefCounted
## Which tool sits in each quickbar slot: ROWS rows of ROW_SIZE slots, one of them active (the
## number keys pick its slots). Row 1 starts with the first tools in key order, row 2 with
## those that don't fit there; the empty slots are for the player's own choices. Kept by tool name (Preferences.quickbar), like pins, so tools added or
## reordered later don't scramble a player's layout. Pure data, unit tested.

const ROWS: int = 2
const ROW_SIZE: int = 10
const EMPTY: int = BuildController.TOOL_NONE

## Per row, a tool id per slot (EMPTY for none).
var rows: Array[PackedInt32Array] = []
var active_row: int = 0


func _init() -> void:
	reset()


## Back to the default: the tools in key order, row after row, then empty slots.
func reset() -> void:
	rows.clear()
	for row: int in ROWS:
		var slots: PackedInt32Array = PackedInt32Array()
		slots.resize(ROW_SIZE)
		slots.fill(EMPTY)
		var tools: Array[int] = UiContent.tool_ids().slice(row * ROW_SIZE, (row + 1) * ROW_SIZE)
		for index: int in tools.size():
			slots[index] = tools[index]
		rows.append(slots)
	active_row = 0


func tool_at(row: int, index: int) -> int:
	return rows[row][index]


## The active row's tools, slot by slot (what the number keys pick).
func active_tools() -> Array[int]:
	var tools: Array[int] = []
	tools.assign(Array(rows[active_row]))
	return tools


## Puts [param tool] in a slot (EMPTY clears it).
func set_tool(row: int, index: int, tool: int) -> void:
	rows[row][index] = tool


## Swaps two slots' tools (dragging one slot onto another, in any row).
func swap(from_row: int, from_index: int, to_row: int, to_index: int) -> void:
	var moved: int = rows[from_row][from_index]
	rows[from_row][from_index] = rows[to_row][to_index]
	rows[to_row][to_index] = moved


func next_row() -> void:
	active_row = (active_row + 1) % ROWS


## The layout as tool names per row ("" for an empty slot), for Preferences.
func to_names() -> Array[PackedStringArray]:
	var result: Array[PackedStringArray] = []
	for slots: PackedInt32Array in rows:
		var names: PackedStringArray = PackedStringArray()
		for tool: int in slots:
			names.append("" if tool == EMPTY else UiContent.tool_name(tool))
		result.append(names)
	return result


## Takes a saved layout ([method to_names]); unknown names become empty slots, missing rows and
## slots keep their defaults. Nothing saved: the default stays.
func from_names(saved: Array) -> void:
	reset()
	for row: int in mini(saved.size(), ROWS):
		var names: PackedStringArray = PackedStringArray(saved[row]) if saved[row] is PackedStringArray or saved[row] is Array \
			else PackedStringArray()
		for index: int in mini(names.size(), ROW_SIZE):
			rows[row][index] = tool_of(names[index])


## Turret names saved before the roster rename (2026-12-21), so old quickbars still load.
const RENAMED: Dictionary[String, String] = {
	"Gun": "Riveter", "Railgun": "Drill", "Mortar": "Charge", "Pulse": "Emitter", "Flame": "Sprayer",
}


## The tool named [param tool_name] (or once named so: RENAMED), or EMPTY.
static func tool_of(tool_name: String) -> int:
	tool_name = RENAMED.get(tool_name, tool_name)
	for tool: int in UiContent.tool_ids():
		if UiContent.tool_name(tool) == tool_name:
			return tool
	return EMPTY
