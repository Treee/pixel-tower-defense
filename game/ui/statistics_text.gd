class_name StatisticsText
extends RefCounted
## The statistics window's tables as text rows: only measured numbers (the wave log, the
## resource flows, the network), nothing estimated. Static and pure, unit tested.

const WAVE_HEADERS: PackedStringArray = ["Wave", "Enemies", "HP", "Kills", "Core", "Ruins", "Rubble", "Ore", "Ammo",
	"Repair", "Acid", "Time", "Turrets"]
const NETWORK_KIND_ORDER: Array[int] = [BuildingCatalog.GUN, BuildingCatalog.RAIL, BuildingCatalog.MORTAR,
	BuildingCatalog.PULSE, BuildingCatalog.FLAME, BuildingCatalog.TRANSMITTER, BuildingCatalog.GENERATOR,
	BuildingCatalog.EXTRACTOR]


## One row per wave, newest first, at most [param limit]: what came, what it cost and earned.
## Ammo and repair are build power sent; rubble and ore are earned (gross).
static func wave_rows(records: Array[WaveLog.Record], limit: int) -> Array[PackedStringArray]:
	var rows: Array[PackedStringArray] = []
	for i: int in range(records.size() - 1, maxi(records.size() - limit, 0) - 1, -1):
		var record: WaveLog.Record = records[i]
		var enemies: int = record.plan.total_count() if record.plan != null else _sum(record.counts)
		rows.append(PackedStringArray([str(record.wave), str(enemies), str(roundi(record.total_hp)), str(record.kills),
			"-%d" % record.core_damage if record.core_damage > 0 else "0", str(record.ruins),
			str(_at(record.earned, ResourceCatalog.RUBBLE)), str(_at(record.earned, ResourceCatalog.ORE)),
			str(_sum(record.ammo_power)), str(record.repair_power), str(record.acid_ate),
			"%d s" % roundi(record.seconds) if record.ended() else "fighting",
			str(record.turrets) if record.ended() else "-"]))
	return rows


## A resource's rows: [name, amount (/ cap), net per second], then one per flow source
## ["", source, rate], biggest income first. [param sources]: rates per source as ResourceFlow
## gives them (uses negative).
static func economy_rows(resource_name: String, amount: int, cap: int, capped: bool, sources: Dictionary,
		net: float) -> Array[PackedStringArray]:
	var rows: Array[PackedStringArray] = [PackedStringArray([resource_name,
		"%d / %d" % [amount, cap] if capped else str(amount), "net %s/s" % CoreResources.signed(net)])]
	var names: Array = sources.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return sources[a] > sources[b])
	for source: String in names:
		if absf(sources[source]) >= 0.05:
			rows.append(PackedStringArray(["", source, "%s/s" % CoreResources.signed(sources[source])]))
	return rows


## The network's rows [label, value] from Buildings.network_stats.
static func network_rows(stats: Dictionary) -> Array[PackedStringArray]:
	var rows: Array[PackedStringArray] = []
	var built: Dictionary = stats["built"]
	for kind: int in NETWORK_KIND_ORDER:
		if built.get(kind, 0) > 0:
			rows.append(PackedStringArray([BuildingCatalog.NAMES[kind], str(built[kind])]))
	rows.append(PackedStringArray(["Blueprints", str(stats["blueprints"])]))
	rows.append(PackedStringArray(["Build power made", "%s/s" % _num(stats["power_rate"])]))
	rows.append(PackedStringArray(["Packets sent", "up to %s/s" % _num(stats["packet_rate"])]))
	rows.append(PackedStringArray(["Link capacity", "%s packets/s" % _num(stats["link_rate"])]))
	rows.append(PackedStringArray(["Packets in flight", str(stats["in_flight"])]))
	var queues: Array = stats["queues"]
	for queue: int in queues.size():
		rows.append(PackedStringArray(["Waiting for %s" % Buildings.QUEUE_NAMES[queue].to_lower(), str(queues[queue])]))
	rows.append(PackedStringArray(["Build power still missing", str(stats["backlog"])]))
	var busiest: Array = stats["busiest"]
	if not busiest.is_empty():
		rows.append(PackedStringArray(["Busiest links", ""]))
		for link: Dictionary in busiest:
			rows.append(PackedStringArray(["  %s - %s" % [link["from"], link["to"]],
				"%d%% of %s/s" % [roundi(link["load"] * 100.0), _num(link["rate"])]]))
	return rows


static func _sum(values: Array[int]) -> int:
	var total: int = 0
	for value: int in values:
		total += value
	return total


static func _at(values: Array[int], index: int) -> int:
	return values[index] if index < values.size() else 0


static func _num(value: float) -> String:
	return String.num(value, 1).trim_suffix(".0")
