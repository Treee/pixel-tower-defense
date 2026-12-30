class_name WorldText
extends RefCounted
## The words for things in the world that aren't the player's buildings: the ground under the
## cursor (material, a debris pile's units), enemies (hover tooltip and card) and dens. Pure,
## so it is unit tested. Each text is a Dictionary: title, status (may be empty), severity
## (BuildingInfo.Severity, the status color) and lines.

## Damage type names, in ElementCatalog.RESIST order (bludgeon, pierce, blast, area).
const DAMAGE_SOURCES: Array[String] = ["guns", "railguns", "mortars", "pulses"]


static func _text(title: String, status: String, severity: BuildingInfo.Severity,
		lines: PackedStringArray) -> Dictionary:
	return {"title": title, "status": status, "severity": severity, "lines": lines}


## Ground the player has never seen, while such ground is black: says nothing about it.
static func undiscovered() -> Dictionary:
	return _text("Undiscovered", "", BuildingInfo.Severity.OK, PackedStringArray())


## The ground at the probe's point (null result: nothing known yet). [param black]: undiscovered
## ground is black, so only that stays unnamed and ground seen before is told as last seen.
static func ground(result: ProbeResult, black: bool = false) -> Dictionary:
	if black and (result == null or not result.is_discovered()):
		return undiscovered()
	if result == null or not (black or result.is_explored()):
		return _text("Unexplored", "", BuildingInfo.Severity.OK, PackedStringArray())
	var lines: PackedStringArray = []
	var units: int = result.pile_units()
	if units > 0:
		lines.append("Pile of %d %s" % [units, "rubble" if result.material == PixelMaterial.RUBBLE else "ore bits"])
	var title: String = PixelMaterial.display_name(result.material)
	if result.material == PixelMaterial.STONE:
		title = PixelMaterial.stone_name(result.hardness)
	var hp: float = PixelMaterial.rock_hp(result.material | (result.hardness << PixelMaterial.HARDNESS_SHIFT))
	if hp > 0.0:
		lines.append("%d HP a pixel" % roundi(hp))
	if PixelMaterial.HINTS.has(result.material):
		lines.append(PixelMaterial.HINTS[result.material])
	if result.too_high:
		lines.append("Turrets dig up to one terrace above their own: move one higher")
		return _text(title, "Too high for the turrets in range", BuildingInfo.Severity.WARNING, lines)
	var status: String = "" if result.is_seen() else "Out of sight: as last seen"
	return _text(title, status, BuildingInfo.Severity.OK, lines)


## A hovered or followed enemy: [param variant] at [param hp_scale] with [param hp] left and
## [param statuses] (StatusCatalog bits) on it, named in the status line.
## Null variant (a slot reused since): only its HP.
static func enemy(variant: EnemyVariant, hp_scale: float, hp: float, alive: bool = true, statuses: int = 0) -> Dictionary:
	if variant == null:
		return _text("Enemy", "", BuildingInfo.Severity.OK, PackedStringArray(["HP %s" % _num(hp)]))
	var title: String = "%s · Lv %d" % [variant.display_name(), variant.level]
	if not alive:
		return _text(title, "Killed", BuildingInfo.Severity.OK, PackedStringArray())
	var lines: PackedStringArray = [
		"HP %s / %s" % [_num(hp), _num(variant.max_hp(hp_scale))],
		"Speed %s px/s · %d px" % [_num(variant.speed()), variant.size],
	]
	if variant.bite(hp_scale) > 0.0:
		lines.append("Bites buildings for %s HP/s" % _num(variant.bite(hp_scale)))
	lines.append("Hits the core for %d" % variant.core_damage())
	lines.append("Drops up to %s rubble, %d%% ore" % [_num(variant.worth(hp_scale)), roundi(minf(variant.ore_drop(), 1.0) * 100.0)])
	var takes: String = damage_taken(variant.resist())
	if takes != "":
		lines.append(takes)
	return _text(title, " · ".join(StatusCatalog.names_of(statuses)), BuildingInfo.Severity.OK, lines)


## A hovered pixel horde stack: [param count] enemies of [param variant] (at [param hp_scale]) on
## one pixel, the top one [param wound] hurt (a share of its HP), its ground carrying
## [param statuses] (StatusCatalog bits). Null variant: only the count.
static func stack(variant: EnemyVariant, hp_scale: float, count: int, wound: float, statuses: int = 0) -> Dictionary:
	if variant == null:
		return _text("Enemies ×%d" % count, "", BuildingInfo.Severity.OK, PackedStringArray())
	var title: String = "%s ×%d · Lv %d" % [variant.display_name(), count, variant.level]
	var hp: float = variant.max_hp(hp_scale)
	var lines: PackedStringArray = ["HP %s each · %s in the stack" % [_num(hp), _num(hp * (count - wound))]]
	if wound > 0.0:
		lines.append("Top one at %s / %s" % [_num(hp * (1.0 - wound)), _num(hp)])
	if variant.bite(hp_scale) > 0.0:
		lines.append("Each bites buildings for %s HP/s" % _num(variant.bite(hp_scale)))
	lines.append("Each hits the core for %d" % variant.core_damage())
	lines.append("Each drops up to %s rubble, %d%% ore" % [_num(variant.worth(hp_scale)), roundi(minf(variant.ore_drop(), 1.0) * 100.0)])
	var takes: String = damage_taken(variant.resist())
	if takes != "":
		lines.append(takes)
	return _text(title, " · ".join(StatusCatalog.names_of(statuses)), BuildingInfo.Severity.OK, lines)


## "Resists railguns ×0.5 · weak to mortars ×1.5", or "" when every type hits normally.
static func damage_taken(resist: Vector4) -> String:
	var resists: PackedStringArray = []
	var weak: PackedStringArray = []
	for i: int in 4:
		if resist[i] < 0.999:
			resists.append("%s ×%s" % [DAMAGE_SOURCES[i], _num(resist[i])])
		elif resist[i] > 1.001:
			weak.append("%s ×%s" % [DAMAGE_SOURCES[i], _num(resist[i])])
	var parts: PackedStringArray = []
	if not resists.is_empty():
		parts.append("Resists " + ", ".join(resists))
	if not weak.is_empty():
		parts.append("weak to " + ", ".join(weak) if not resists.is_empty() else "Weak to " + ", ".join(weak))
	return " · ".join(parts)


## A den in [param state] (DenDirector.State): [param left] enemies still inside (a sleeping
## den's would-be horde), of [param kinds]. [param noise_on]: noise can wake it, by how
## [param restless] it is.
static func den(state: DenDirector.State, left: int, kinds: String, restless: float = 0.0,
		stir_at: float = 0.5, noise_on: bool = true) -> Dictionary:
	var lines: PackedStringArray = []
	if kinds != "" and state != DenDirector.State.EMPTY:
		lines.append(kinds)
	match state:
		DenDirector.State.ASLEEP:
			if noise_on:
				lines.append("A building near it, a hit or noise wakes it")
				lines.append("Restless from noise: %d%%" % roundi(restless * 100.0))
			else:
				lines.append("A building near it or a hit wakes it")
			if noise_on and restless >= stir_at:
				return _text("Den", "Stirring: about %d enemies inside" % left, BuildingInfo.Severity.DANGER, lines)
			return _text("Den", "Asleep: about %d enemies inside" % left, BuildingInfo.Severity.WARNING, lines)
		DenDirector.State.WAITING:
			return _text("Den", "Waking: %d enemies inside" % left, BuildingInfo.Severity.DANGER, lines)
		DenDirector.State.POURING:
			lines.append("Its boss comes out last and spills essence when it dies")
			return _text("Den", "Pouring out: %d enemies left" % left, BuildingInfo.Severity.DANGER, lines)
	lines.append("Its boss is out; the den is crumbling")
	return _text("Den", "Empty", BuildingInfo.Severity.OK, lines)


## A nest (the player knows it as a burrow, user 2026-12-17: an exit of the horde's tunnels,
## it can't be destroyed): how stirred up noise has made it ([param activity] 0 to 1) and its share of the
## stream ([param rate], a multiplier). Without noise ([param noise_on]) it always streams the same.
static func nest(activity: float, rate: float, noise_on: bool = true) -> Dictionary:
	if not noise_on:
		return _text("Burrow", "Active", BuildingInfo.Severity.WARNING,
			["An exit of the horde's tunnels: can't be destroyed, only held"])
	var lines: PackedStringArray = ["An exit of the horde's tunnels: can't be destroyed, only held", "Streaming %s× the usual" % _num(snappedf(rate, 0.1))]
	if activity >= 0.66:
		return _text("Burrow", "Stirred up: %d%%" % roundi(activity * 100.0), BuildingInfo.Severity.DANGER, lines)
	if activity >= 0.2:
		return _text("Burrow", "Restless: %d%%" % roundi(activity * 100.0), BuildingInfo.Severity.WARNING, lines)
	return _text("Burrow", "Quiet", BuildingInfo.Severity.OK, lines)


static func _num(value: float) -> String:
	return String.num(value, 1).trim_suffix(".0")
