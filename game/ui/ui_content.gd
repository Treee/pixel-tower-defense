class_name UiContent
extends RefCounted
## The UI's view of the game's content: resource and build-tool names, colors, icons and the
## rules the HUD shows them by. UI modules ask here instead of indexing the catalogs, so a later
## content registry (namespaced ids, mods) only changes this file.

## A capped resource's gauge turns amber from this share of its cap.
const NEAR_FULL: float = 0.9


static func resource_ids() -> Array[int]:
	var ids: Array[int] = []
	for resource: int in ResourceCatalog.count():
		ids.append(resource)
	return ids


static func resource_name(resource: int) -> String:
	return ResourceCatalog.NAMES[resource]


static func resource_color(resource: int) -> Color:
	return ResourceCatalog.COLORS[resource]


static func resource_icon(resource: int, scale: int = 2) -> Texture2D:
	return UiIcons.resource(resource, scale)


## Whether [param resource] has a real storage cap (one the player can raise). Others show
## their amount without a gauge.
static func is_capped(resource: int) -> bool:
	return UpgradeCatalog.storage_track(resource) >= 0


## Whether a full store of [param resource] is a problem worth an amber gauge: income past the
## cap is lost. Not for the build-power pool, which only stops making power when full.
static func warns_when_full(resource: int) -> bool:
	return is_capped(resource) and resource != ResourceCatalog.POWER


## Build-catalog categories, in the order the catalog lists them.
const TOOL_CATEGORIES: PackedStringArray = ["Defense", "Network", "Economy", "Tools"]


## The catalog category of [param tool_id] (one of TOOL_CATEGORIES).
static func tool_category(tool_id: int) -> String:
	if BuildingCatalog.is_turret(tool_id) or tool_id == BuildingCatalog.REFINERY:
		return "Defense"
	match tool_id:
		BuildingCatalog.TRANSMITTER:
			return "Network"
		BuildingCatalog.GENERATOR, BuildingCatalog.EXTRACTOR:
			return "Economy"
	return "Tools"


## The build tools in key order (the number keys 1-9, 0).
static func tool_ids() -> Array[int]:
	return BuildController.TOOL_ORDER.duplicate()


static func tool_name(tool_id: int) -> String:
	match tool_id:
		BuildController.TOOL_WALL:
			return "Wall"
		BuildController.TOOL_MARK:
			return "Mark"
	return BuildingCatalog.NAMES[tool_id] if tool_id >= 0 and tool_id < BuildingCatalog.NAMES.size() else "?"


static func tool_icon(tool_id: int, scale: int = 4) -> Texture2D:
	return UiIcons.tool(tool_id, scale)


## Whether [param tool_id] places a building (with a rubble price and a build-power cost).
static func is_building(tool_id: int) -> bool:
	return tool_id >= 0 and tool_id < BuildingCatalog.NAMES.size()


## The hover text of a tool: what it does and what it costs. [param price]: its rubble
## price now (a generator's rises).
static func tool_description(tool_id: int, price: int, locked: bool) -> String:
	var lines: PackedStringArray = [tool_name(tool_id)]
	match tool_id:
		BuildController.TOOL_WALL:
			lines.append("Paint walls: 1 rubble per stroke.")
		BuildController.TOOL_MARK:
			lines.append("Drag to mark stone and ore to dig; right drag clears marks.")
			lines.append("Turrets with no enemy to shoot dig the marked rock in their sight (a shot of ammo each); transmitters pick up what drops.")
		_:
			lines.append(BuildingCatalog.DESCRIPTIONS[tool_id] + ".")
			lines.append("Costs %d rubble to place, then %d build power to build." % [price, BuildingCatalog.COSTS[tool_id]])
			if tool_id == BuildingCatalog.GENERATOR:
				lines.append("Each generator you own raises the price (Generator design upgrade lowers the rise).")
	if locked:
		lines.append("Locked: unlock it in Upgrades (U).")
	return "\n".join(lines)


## What [param milestone] gives, e.g. "Drill unlocked for good".
static func milestone_reward(milestone: MilestoneCatalog.Milestone) -> String:
	if milestone.turret >= 0:
		return "%s unlocked for good" % tool_name(milestone.turret)
	return "+%s tech points" % grouped_number(milestone.points)


static func milestone_icon(milestone: MilestoneCatalog.Milestone, scale: int = 2) -> Texture2D:
	if milestone.turret >= 0:
		return UiIcons.building(milestone.turret, scale)
	return UiIcons.symbol(&"tech", scale, MilestoneCatalog.RARITY_COLORS[milestone.rarity])


## A whole number with its thousands apart: 1234567 -> "1,234,567".
static func grouped_number(value: int) -> String:
	var digits: String = str(absi(value))
	for at: int in range(digits.length() - 3, 0, -3):
		digits = digits.insert(at, ",")
	return "-" + digits if value < 0 else digits


## A big number in short: 1250 -> "1.2k", 3e6 -> "3M". Rounded down, so a goal never looks
## reached before it is.
static func short_number(value: float) -> String:
	var units: PackedStringArray = ["", "k", "M", "B", "T"]
	var index: int = 0
	while value >= 1000.0 and index < units.size() - 1:
		value /= 1000.0
		index += 1
	if index == 0:
		return str(floori(value))
	return ("%.1f" % (floorf(value * 10.0 + 0.0001) / 10.0)).trim_suffix(".0") + units[index]
