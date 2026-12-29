class_name InspectorText
extends RefCounted
## The words the inspector and the cursor tooltips show, made from BuildingInfo snapshots,
## SelectionSummary and BuildController.placement_preview. Static and free of nodes, so it is
## unit tested; the scenes only lay the results out.

## Placement tooltip warning: the building would stand inside a sleeping den's wake radius.
const WAKES_DEN: String = "Wakes a sleeping den"


## One decimal at most: 2, 2.5.
static func num(value: float) -> String:
	return String.num(value, 1).trim_suffix(".0")


static func percent(share: float) -> String:
	return "%+d%%" % roundi(share * 100.0)


## Label/value pairs for the inspector's stat list, by what the building can do.
static func stats(info: BuildingInfo) -> Array[PackedStringArray]:
	var rows: Array[PackedStringArray] = []
	if info.has_combat:
		rows.append(PackedStringArray(["Damage", "%s /s%s" % [num(info.dps), _bonus(info.damage_bonus + info.rate_bonus)]]))
		rows.append(PackedStringArray(["Range", "%s px%s" % [num(info.reach), _bonus(info.reach_bonus)]]))
	if info.has_level and info.level_bonus != "":
		rows.append(PackedStringArray(["Level bonus", info.level_bonus]))
	if info.has_output:
		rows.append(PackedStringArray(["Makes", "%s build power/s" % num(info.power_rate)]))
	if info.has_extraction:
		rows.append(PackedStringArray(["Makes", "%s rubble/s" % num(info.rubble_rate)]))
		if info.vent_gas != VentSpot.NONE:
			rows.append(PackedStringArray(["Vent", VentSpot.GAS_NAMES[info.vent_gas].capitalize()]))
	if info.is_relay:
		rows.append(PackedStringArray(["Builds", "%s build power/s" % num(info.build_rate)]))
		rows.append(PackedStringArray(["In reach", "%d to build or repair" % info.work_count]))
	if info.is_core and info.waiting_counts.size() >= 3:
		rows.append(PackedStringArray(["Waiting", "%d repairs, %d empty turrets, %d blueprints" % [info.waiting_counts[0],
			info.waiting_counts[1], info.waiting_counts[2]]]))
	return rows


static func _bonus(share: float) -> String:
	return "  (%s)" % percent(share) if absf(share) >= 0.005 else ""


## The meter rows a building shows: [label, value, maximum, text]. Health only when damaged,
## ammo only for turrets, build progress only while not built.
static func meters(info: BuildingInfo) -> Array[Array]:
	var rows: Array[Array] = []
	if not info.is_built():
		rows.append(["Build", float(info.build_progress), float(maxi(info.build_cost, 1)),
			"%d / %d" % [info.build_progress, info.build_cost]])
		return rows
	if info.is_damaged():
		rows.append(["Health", info.hp, info.max_hp, "%d / %d" % [ceili(info.hp), roundi(info.max_hp)]])
	if info.has_ammo:
		rows.append(["Ammo", info.ammo, maxf(info.magazine, 1.0), "%d / %d" % [floori(info.ammo), roundi(info.magazine)]])
	if info.has_store:
		rows.append(["Rubble", info.store_rubble, maxf(info.store_cap, 1.0), "%d / %d" % [floori(info.store_rubble), floori(info.store_cap)]])
		rows.append(["Ore", info.store_ore, maxf(info.store_cap, 1.0), "%d / %d" % [floori(info.store_ore), floori(info.store_cap)]])
	if info.has_level:
		if info.next_xp > 0.0:
			rows.append(["Level %d" % info.level, info.xp, info.next_xp, "%d / %d" % [floori(info.xp), roundi(info.next_xp)]])
		else:
			rows.append(["Level %d" % info.level, 1.0, 1.0, "max"])
	return rows


## The hover tooltip's body: a few quick facts, no controls.
static func hover_lines(info: BuildingInfo) -> PackedStringArray:
	var lines: PackedStringArray = PackedStringArray()
	if info.is_built() and info.is_damaged():
		lines.append("Health %d / %d" % [ceili(info.hp), roundi(info.max_hp)])
	if info.is_built() and info.has_ammo:
		lines.append("Ammo %d / %d" % [floori(info.ammo), roundi(info.magazine)])
	if info.has_combat:
		lines.append("%s damage/s · range %s px" % [num(info.dps), num(info.reach)])
	if info.has_level:
		lines.append("Level %d%s" % [info.level, " (max)" if info.next_xp <= 0.0 else ""])
	if info.has_store:
		lines.append("%d rubble, %d ore held" % [floori(info.store_rubble), floori(info.store_ore)])
	if info.has_output:
		lines.append("%s build power/s" % num(info.power_rate))
	if info.has_extraction and info.is_built():
		lines.append("%s rubble/s" % num(info.rubble_rate))
	if info.is_relay:
		lines.append("builds %s/s · %d in reach" % [num(info.build_rate), info.work_count])
	return lines


## The group view's lines for a selection: total and trouble.
static func group_lines(summary: SelectionSummary) -> PackedStringArray:
	var lines: PackedStringArray = PackedStringArray()
	if summary.dps > 0.0:
		lines.append("%s damage/s from the built turrets" % num(summary.dps))
	var problems: String = ", ".join(summary.problems())
	lines.append("All working" if problems.is_empty() else problems[0].to_upper() + problems.substr(1))
	return lines


## The placement tooltip: [title, lines, severity, plain], severity as BuildingInfo.Severity;
## the first plain lines are facts (cost), the rest are the warnings or refusals the severity is
## about. See BuildController.placement_preview.
static func placement(preview: Dictionary) -> Array:
	if preview.get("move", false):
		return _move_placement(preview)
	var lines: PackedStringArray = PackedStringArray()
	var severity: BuildingInfo.Severity = BuildingInfo.Severity.OK
	var kind: int = preview["kind"]
	var count: int = preview["count"]
	var placeable: int = preview["placeable"]
	var title: String = BuildingCatalog.NAMES[kind] if count == 1 else "%s × %d" % [BuildingCatalog.NAMES[kind], count]
	if placeable > 0:
		var prefix: String = "Places %d of %d: " % [placeable, count] if placeable < count else ""
		lines.append("%s%d rubble (you have %d)" % [prefix, preview["cost"], preview["budget"]])
		lines.append("Then %d build power, up to %s/s here" % [preview["power"], num(preview.get("rate", 0.0))])
	else:
		lines.append("%d rubble each (you have %d)" % [preview.get("price", 0), preview["budget"]])
	if preview.get("rubble_rate", 0.0) > 0.0:
		lines.append("Makes %s rubble/s from %s" % [num(preview["rubble_rate"]), VentSpot.GAS_NAMES[preview["vent_gas"]]])
	var plain: int = lines.size()
	if placeable < count:
		severity = BuildingInfo.Severity.WARNING if placeable > 0 else BuildingInfo.Severity.DANGER
		lines.append_array(preview["reasons"])
	if preview.get("wakes_den", false) and placeable > 0:
		lines.append(WAKES_DEN)
		if severity == BuildingInfo.Severity.OK:
			severity = BuildingInfo.Severity.WARNING
	return [title, lines, severity, plain]


static func _move_placement(preview: Dictionary) -> Array:
	var count: int = preview["count"]
	var what: String = BuildingCatalog.NAMES[preview["kind"]] if preview["kind"] >= 0 else "building"
	var title: String = "Move %s" % what if count == 1 else "Move %d %ss" % [count, what.to_lower()]
	var lines: PackedStringArray = PackedStringArray()
	if preview["valid"]:
		lines.append("Free · keeps level and settings")
		if preview.get("wakes_den", false):
			lines.append(WAKES_DEN)
			return [title, lines, BuildingInfo.Severity.WARNING, 1]
		return [title, lines, BuildingInfo.Severity.OK, 1]
	lines.append("Can't put it down here:" if count == 1 else "Can't put them down here:")
	lines.append_array(preview["reasons"])
	return [title, lines, BuildingInfo.Severity.DANGER, 1]
