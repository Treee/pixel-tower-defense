class_name WaveLog
extends RefCounted
## The per-wave tuning readout: what each wave brought and how the run did against it.
## A record runs from its wave's start to the next wave's start, so the economy numbers
## include the break after the fight; the fight's length and the turret count are taken
## when the wave ends ([method finish]). Pure data, so it can be tested.


class Record:
	extends RefCounted
	var wave: int = 0
	## What the wave brought, as planned (the wave carousel shows past waves from it).
	var plan: WavePlan = null
	var counts: Array[int] = []
	var total_hp: float = 0.0
	var kills: int = 0
	var core_damage: int = 0
	## Seconds from the wave's start to its end (0 until it ends).
	var seconds: float = 0.0
	## Turrets built when the wave ended (-1 until it ends).
	var turrets: int = -1
	## Per ResourceCatalog id.
	var earned: Array[int] = []
	var spent: Array[int] = []
	## Build power sent as ammo, per turret kind.
	var ammo_power: Array[int] = []
	## Buildings wrecked by enemies (turned into ruins) and build power sent to repair them.
	var ruins: int = 0
	var repair_power: int = 0
	## Rubble and ore-bit units acid dissolved from piles on the ground.
	var acid_ate: int = 0
	## Built turrets per kind when the wave ended.
	var turret_mix: Array[int] = []
	## The base's turret damage per second when the wave ended (Buildings.total_dps), and what
	## the boss curve expects at this wave (WaveDirector.expected_dps); 0 = not measured.
	var dps: float = 0.0
	var expected_dps: float = 0.0
	## Rubble earned per flow source (RunState sources: "Salvage", "Core pickup", ...).
	var rubble_sources: Dictionary[String, int] = {}
	## How each boss that ended during this record went ("W10 boss killed", "W15 boss reached
	## the core with 40% HP"), in order.
	var bosses: PackedStringArray = PackedStringArray()

	func ended() -> bool:
		return turrets >= 0

	## The measurement line: ammo burned per turret kind (total, turrets, per turret), build
	## power made, and where the rubble came from.
	func burn_summary() -> String:
		var parts: PackedStringArray = PackedStringArray()
		for kind: int in ammo_power.size():
			var count: int = turret_mix[kind] if kind < turret_mix.size() else 0
			if ammo_power[kind] > 0 or count > 0:
				parts.append("%s %d/%d (%s each)" % [BuildingCatalog.NAMES[kind].to_lower(), ammo_power[kind], count,
					String.num(ammo_power[kind] / float(maxi(count, 1)), 1)])
		var sources: PackedStringArray = PackedStringArray()
		for source: String in rubble_sources:
			sources.append("%s %d" % [source.to_lower(), rubble_sources[source]])
		return "W%d burn: ammo power %s | repair power %d | power made %d | rubble from %s" % [wave,
			", ".join(parts) if not parts.is_empty() else "none", repair_power, earned[ResourceCatalog.POWER],
			", ".join(sources) if not sources.is_empty() else "nothing"]

	## One line for the overlay and the log.
	func summary() -> String:
		var economy: PackedStringArray = PackedStringArray()
		for resource: int in earned.size():
			economy.append("%s +%d/-%d" % [ResourceCatalog.NAMES[resource].to_lower(), earned[resource], spent[resource]])
		var mix: PackedStringArray = PackedStringArray()
		for kind: int in counts.size():
			if counts[kind] > 0:
				mix.append("%d %s" % [counts[kind], EnemyCatalog.NAMES[kind].to_lower()])
		var fight: String = "%ds, %d turrets" % [roundi(seconds), turrets] if ended() else "fighting"
		if ended() and expected_dps > 0.0:
			fight += ", dps %d of %d expected" % [roundi(dps), roundi(expected_dps)]
		if not bosses.is_empty():
			fight += ", " + ", ".join(bosses)
		return "W%d: %s (%d HP) | kills %d, core -%d, ruins %d, acid ate %d | %s | %s" % [
			wave, ", ".join(mix), roundi(total_hp), kills, core_damage, ruins, acid_ate, fight, ", ".join(economy)]


var records: Array[Record] = []
var _last_amounts: Dictionary[int, int] = {}


## Starts the record for the wave in [param plan].
func begin(plan: WavePlan) -> void:
	var record: Record = Record.new()
	record.wave = plan.wave
	record.plan = plan
	record.counts = plan.counts.duplicate()
	record.total_hp = plan.total_hp()
	record.earned.resize(ResourceCatalog.count())
	record.spent.resize(ResourceCatalog.count())
	record.ammo_power.resize(BuildingCatalog.TURRET_KINDS)
	records.append(record)


## Ends the current wave's fight after [param seconds], with [param turrets] built
## ([param mix]: built turrets per kind, for the burn measurement; [param dps] the base's turret
## damage per second and [param expected_dps] the boss curve's, for the power readout).
func finish(seconds: float, turrets: int, mix: Array[int] = [], dps: float = 0.0, expected_dps: float = 0.0) -> Record:
	var record: Record = current()
	if record != null and not record.ended():
		record.seconds = seconds
		record.turrets = turrets
		record.turret_mix = mix.duplicate()
		record.dps = dps
		record.expected_dps = expected_dps
	return record


## Counts build power sent as ammo to a turret of [param kind].
func add_ammo(kind: int, power: int) -> void:
	if current() != null and kind >= 0 and kind < current().ammo_power.size():
		current().ammo_power[kind] += power


## Counts a building wrecked by enemies.
func add_ruin(_slot: int) -> void:
	if current() != null:
		current().ruins += 1


## Counts pile units acid dissolved.
func add_acid_ate(units: int) -> void:
	if current() != null and units > 0:
		current().acid_ate += units


## Counts build power sent to repair buildings.
func add_repair(power: int) -> void:
	if current() != null:
		current().repair_power += power


## Feeds RunState.resource_flowed: rubble income is counted per source.
func observe_flow(resource: int, source: String, amount: int) -> void:
	if resource == ResourceCatalog.RUBBLE and amount > 0 and current() != null:
		current().rubble_sources[source] = current().rubble_sources.get(source, 0) + amount


## The record of wave [param number], or null if it hasn't started.
func record_of(number: int) -> Record:
	for i: int in range(records.size() - 1, -1, -1):
		if records[i].wave == number:
			return records[i]
	return null


## The latest record (the wave being fought, or the last one), or null before wave 1.
func current() -> Record:
	return records.back() if not records.is_empty() else null


func add_kills(count: int) -> void:
	if current() != null:
		current().kills += count


## Notes how a boss ended ([param note], e.g. "W10 boss killed") in the current record.
func add_boss_end(note: String) -> void:
	if current() != null:
		current().bosses.append(note)


func add_core_damage(amount: int) -> void:
	if current() != null:
		current().core_damage += amount


## Feeds a resource's new total (RunState.resource_changed); the change since the last
## total counts as earned or spent. The first total of each resource is only remembered.
func observe_resource(resource: int, amount: int) -> void:
	if _last_amounts.has(resource) and current() != null:
		var change: int = amount - _last_amounts[resource]
		if change > 0:
			current().earned[resource] += change
		else:
			current().spent[resource] -= change
	_last_amounts[resource] = amount


## The last [param count] records' summaries, oldest first.
func recent_lines(count: int) -> PackedStringArray:
	var lines: PackedStringArray = PackedStringArray()
	for i: int in range(maxi(records.size() - count, 0), records.size()):
		lines.append(records[i].summary())
	return lines
