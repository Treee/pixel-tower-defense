class_name SelectionSummary
extends RefCounted
## What a selection of several buildings adds up to, from their BuildingInfo snapshots: how
## many of each kind, how many are in each kind of trouble, and the extractor modes in it
## (several modes = mixed). The inspector's group view shows it.

var total: int = 0
## BuildingCatalog kind -> how many are selected, in catalog order.
var kinds: Dictionary[int, int] = {}
var blueprints: int = 0
var ruins: int = 0
var damaged: int = 0
var low_ammo: int = 0
var dark: int = 0
var disconnected: int = 0
## Extractor mode -> how many selected extractors use it.
var modes: Dictionary[int, int] = {}
var dps: float = 0.0


static func of(infos: Array[BuildingInfo]) -> SelectionSummary:
	var summary: SelectionSummary = SelectionSummary.new()
	var counts: Dictionary[int, int] = {}
	for info: BuildingInfo in infos:
		summary.total += 1
		counts[info.kind] = counts.get(info.kind, 0) + 1
		match info.state:
			BuildingInfo.State.BLUEPRINT:
				summary.blueprints += 1
			BuildingInfo.State.REBUILDING, BuildingInfo.State.RUIN_UNPAID:
				summary.ruins += 1
		if info.is_damaged():
			summary.damaged += 1
		if info.is_low_ammo():
			summary.low_ammo += 1
		if info.dark_seconds > 0.0:
			summary.dark += 1
		if not info.connected:
			summary.disconnected += 1
		if info.has_mode:
			summary.modes[info.mode] = summary.modes.get(info.mode, 0) + 1
		if info.has_combat and info.is_built():
			summary.dps += info.dps
	var order: Array[int] = counts.keys()
	order.sort()
	for kind: int in order:
		summary.kinds[kind] = counts[kind]
	return summary


## Extractors in the selection.
func extractors() -> int:
	var count: int = 0
	for mode: int in modes:
		count += modes[mode]
	return count


## The extractors' shared mode, or -1 when they differ (or there are none).
func shared_mode() -> int:
	return modes.keys()[0] if modes.size() == 1 else -1


## The trouble in the selection, as short phrases ("2 blueprints", "1 low on ammo").
func problems() -> PackedStringArray:
	var lines: PackedStringArray = PackedStringArray()
	for pair: Array in [[blueprints, "blueprint", "blueprints"], [ruins, "ruin", "ruins"],
			[damaged, "damaged", "damaged"], [low_ammo, "low on ammo", "low on ammo"],
			[dark, "dark", "dark"], [disconnected, "not connected", "not connected"]]:
		if pair[0] > 0:
			lines.append("%d %s" % [pair[0], pair[1] if pair[0] == 1 else pair[2]])
	return lines
