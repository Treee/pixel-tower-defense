class_name Buildings
extends Node2D
## All of the player's buildings and the supply network between them. Placing a building costs
## rubble (buy; a generator's price rises with each one owned); the blueprint is then built by
## build power; turrets fire ammo, which is build power too, turned into shots the moment it
## reaches them. Everything travels as packets along links:
## - the core and built, connected generators make build power (free), stored in the core's
##   pool (RunState, ResourceCatalog.POWER, capped); [member overdrive] doubles that and every
##   packet rate, and then each point costs rubble;
## - the core and each generator send packets out of the pool at their own rates; who gets
##   the next one is up to the relays' supply modes and connection order ([member scheduler]);
## - built transmitters pick up the rubble and ore lying within their link range (what kills
##   throw and turrets dig loose, on the GPU) into their stores and ship them to the core as
##   packets;
## - ground enemies bite buildings in their way (on the GPU); a damaged building asks for build
##   power to repair it, and a wrecked one becomes a ruin: a blueprint again that rebuilds by
##   itself once its placement rubble is paid again (turret XP is kept).
## Draws links, blueprints and packets; built buildings themselves are drawn by the GPU world
## (see [signal building_built]).

## A building finished (or a built one moved): the GPU world should show and run it with
## [param ammo] shots loaded (a transmitter: rubble, plus [param ore]), with its XP and
## [param wear] (damage taken).
signal building_built(slot: int, at: Vector2, kind: int, ammo: float, ore: float, xp: float, wear: float)
## A building was sold or a built one is gone: the GPU world should drop it.
signal building_removed(slot: int)
## An ammo packet reached the turret in [param slot]. Also sent with negative amounts when an
## transmitter ships rubble or [param ore] out of its stores.
signal ammo_delivered(slot: int, shots: float, ore: float)
## [param power] build power left the pool as ammo for a turret of [param kind] (tuning readout).
signal ammo_sent(kind: int, power: int)
## A repair packet reached [param slot]: the GPU world should take [param hp] off its wear.
signal repaired(slot: int, hp: float)
## [param power] build power left the pool to repair a building (tuning readout).
signal repair_sent(power: int)
## Enemies wrecked the building in [param slot]: it is a ruin (a blueprint) now.
signal building_ruined(slot: int)
## A refinery's aura gave the turret in [param slot] [param shots] element charges (the GPU
## world adds them).
signal element_delivered(slot: int, shots: float)
## The turret in [param slot] came into a refinery's aura: its shots carry [param element]
## (an ElementCatalog id) while its charges last.
signal element_changed(slot: int, element: int)


## Build power per second the core makes (3 until 2026-12-15, user: 10).
@export var core_power_rate: float = 10.0
## Packets per second the core sends out of the pool (construction or ammo); kept equal to
## core_power_rate so it can send what it makes (was 4).
@export var core_packet_rate: float = 10.0
## Build power per second each built, connected generator makes.
@export var generator_power_rate: float = 2.0
## Packets per second each built, connected generator sends (its own branch first).
@export var generator_packet_rate: float = 2.0
## Overdrive: build power output, packet rates and link capacity are multiplied by this...
@export var overdrive_boost: float = 2.0
## ...and each point of build power costs this much rubble while it is on (build power is
## otherwise free; 2026-12-13).
@export var overdrive_rubble_per_power: int = 1
## Shipments per second each connected transmitter sends from its store to the core (each
## carries up to BuildingCatalog.AMMO_PER_PACKET of rubble or ore).
@export var store_ship_rate: float = 2.0
## Seconds a transmitter holds a part load before shipping it anyway (full loads go at once).
@export var store_ship_wait: float = 2.0
## Element charges a turret in a refinery's aura keeps on hand, in build power's worth of
## its shots; it is topped up once it falls below half of that.
@export var element_reserve_power: float = 2.0
## How fast packets travel along links, in world pixels per second.
@export var packet_speed: float = 30.0
## Network link range in world pixels (relays to relays, relays to buildings). 28 since
## 2026-12-23 (user: a little more range; was 24).
@export var link_range: float = 28.0
## How many of its nearest transmitters in reach each relay links to (the mesh packets choose
## routes on; 0: a tree, one way to the core). See Network.
@export var mesh_neighbors: int = 4
## Packets per second one link lets in, per direction (see LinkGate); a packet waits at
## the relay while its next link is full. 6 since 2026-12-23 (was 4: one trunk out of the
## core ran full from W10 while the pool sat full).
@export var link_capacity: float = 6.0
## Link color by load (packets per second over capacity, 0 to 1): white idle, green healthy,
## yellow half full, red at 90%, deep red when full. Built in code when left empty.
@export var link_load_colors: Gradient
## Glow around busy links: halo opacity at full load (idle links don't glow).
@export_range(0.0, 1.0, 0.05) var link_glow: float = 0.35
## Widest halo, in world pixels, at full load.
@export_range(0.5, 6.0, 0.25) var link_glow_width: float = 3.0
## Minimum distance between building centers, in world pixels.
@export var spacing: float = 6.0
## HP of wear one build power repairs.
@export var repair_per_power: float = 5.0
## The HP bar shows only below this share of full HP (a building above it draws none).
@export_range(0.0, 1.0, 0.05) var hp_bar_below: float = 0.95
## The ammo bar shows only below this share of a full magazine, so firing turrets stay quiet.
@export_range(0.0, 1.0, 0.05) var ammo_bar_below: float = 0.5

const POWER_COLOR: Color = Color(1.0, 0.85, 0.4)
const AMMO_COLOR: Color = Color(1.0, 0.45, 0.35)
const RUBBLE_COLOR: Color = Color(0.8, 0.6, 0.4)
const ORE_COLOR: Color = Color(0.95, 0.55, 0.3)
const LEVEL_COLOR: Color = Color(1.0, 1.0, 0.85)
const REPAIR_COLOR: Color = Color(0.45, 1.0, 0.55)
const RUIN_COLOR: Color = Color(1.0, 0.3, 0.2)
const DARK_LINK_COLOR: Color = Color(0.5, 0.5, 0.6, 0.2)
## HP bar colors: healthy, then wrecked.
const HP_FULL_COLOR: Color = Color(0.4, 1.0, 0.45)
const HP_LOW_COLOR: Color = Color(1.0, 0.25, 0.15)
const BLUEPRINT_ALPHA: float = 0.45

var layout: BuildingLayout = BuildingLayout.new()
var network: Network = Network.new()
## Who gets the next packet: each relay's supply mode and connection order.
var scheduler: SupplyScheduler = SupplyScheduler.new()
## The core's overdrive switch (see [member overdrive_boost]).
var overdrive: bool = false

var _run_state: RunState
var _clock: float = 0.0
# Blueprint slot -> when it was placed (oldest is served first).
var _build_since: Dictionary[int, float] = {}
# Build power on its way to each blueprint (so it isn't sent twice).
var _power_in_flight: Dictionary[int, int] = {}
# Turret slot -> ammo it has, as last read from the GPU plus deliveries since.
var _ammo: Dictionary[int, float] = {}
var _ammo_in_flight: Dictionary[int, float] = {}
# Turret slot -> since when it has wanted ammo.
var _ammo_since: Dictionary[int, float] = {}
# Turret slot -> its element charges, as last read from the GPU plus charges sent since.
var _element_shots: Dictionary[int, float] = {}
# Turret slot -> the element a refinery's aura gave it (sent once per change).
var _aura_element: Dictionary[int, int] = {}
# Refinery slot -> the element the player set on it (absent = BuildingCatalog.REFINERY_ELEMENT).
# Kept through moves and ruins, dropped on sale.
var _refinery_element: Dictionary[int, int] = {}
# Transmitter slot -> (rubble, ore) in its stores, as last read from the GPU minus shipments since.
var _store: Dictionary[int, Vector2] = {}
## Turrets' XP (damage dealt), read from the GPU; see TurretLevels.
var _xp: Dictionary[int, float] = {}
# Built building slot -> damage taken (as last read from the GPU, minus repairs since).
var _wear: Dictionary[int, float] = {}
# Repair HP on its way to each building, and since when it has wanted repairs.
var _repair_in_flight: Dictionary[int, float] = {}
var _repair_since: Dictionary[int, float] = {}
# Ruins (wrecked buildings waiting to be rebuilt), and those whose rubble isn't paid yet.
var _ruined: Dictionary[int, bool] = {}
var _unpaid: Dictionary[int, bool] = {}
# Game clock time until which each building is dark after an electric enemy's EMP (GPU
# readback): no firing or gathering (GPU), no relaying, sending or shipping (here).
var _dark_until: Dictionary[int, float] = {}
# Fractional packets made so far, per source (Network.CORE or a generator slot).
var _charge: Dictionary[int, float] = {}
# Built transmitter position -> its slot, for crediting packets that pass (see _enter).
var _relay_at: Dictionary[Vector2, int] = {}
# Transmitter slot -> seconds since it last shipped a part load (see store_ship_wait).
var _ship_wait: Dictionary[int, float] = {}
# Fractional build power made so far.
var _production_charge: float = 0.0
var _packets: Array[Packet] = []
# True once the core has fallen: nothing is made, sent or shipped any more.
var _shut_down: bool = false
# Source (core or generator) -> the queue it serves next.
var _queue_turn: Dictionary[int, int] = {}
# The target of the packet _serve_queue sent last.
var _last_target: int = BuildingLayout.NO_BUILDING
# This frame's request queues, shared by every source (_shared_queues); empty between frames.
var _frame_queues: Array[SupplyQueue] = []
var _gate: LinkGate = LinkGate.new()
# Upgrade multipliers (see apply_upgrade).
var _speed_scale: float = 1.0
var _size_scale: float = 1.0
var _rate_scale: float = 1.0
var _core_scale: float = 1.0
var _store_scale: float = 1.0
var _ammo_scale: float = 1.0
var _magazine_scale: float = 1.0
var _generator_rise: float = UpgradeCatalog.BASE_GENERATOR_RISE
var _capacity_scale: float = 1.0
# Turret kind -> combat upgrade multipliers (damage, fire rate, range); only read for the UI,
# the GPU gets its own copy from main.
var _combat_scales: Dictionary[int, Vector3] = {}
# Rubble paid for each building's placement (refunded when sold).
var _paid: Dictionary[int, int] = {}
# Packet size above 1 that hasn't made a whole load yet (packets carry whole loads; this
# carries the fraction over to later packets so the average matches the upgrade).
var _size_carry: float = 0.0


## What a packet carries: build power for a blueprint, build power for a turret (shots once
## it arrives), or goods for the core.
enum Cargo { POWER, AMMO, RUBBLE, ORE, REPAIR }
## The three request queues (user, 2026-12-15): repairs, ammo and construction each keep their
## own line and order, and every core or generator serves them in turn (a queue with nothing
## waiting passes its turn on), so a long build order never holds up ammo or repairs.
enum Queue { REPAIR, AMMO, BUILD }
## _shared_queues' fourth queue: the transmitter blueprints of BUILD (served first).
const BUILD_RELAYS: int = 3
const QUEUE_NAMES: Array[String] = ["Repair", "Ammo", "Construction"]
## What a packet standing at a node did about its next leg.
enum Step { MOVED, WAITING, LOST }
## Trouble worth a marker over the building and an alert (see [method problems]), most urgent
## first. Normal construction and routine damage are not trouble.
enum Problem { RUIN, DISCONNECTED, DARK, NO_AMMO, STORE_FULL }
const PROBLEM_NAMES: Array[String] = ["Ruin waiting for rubble", "Not connected", "Dark (EMP)", "Out of ammo",
	"Store full"]
## A turret counts as out of ammo once it has waited this long with none on its way.
const AMMO_ALERT_SECONDS: float = 3.0


## One packet on its way to [member target] (a slot, or Network.CORE for goods), one link
## (leg) at a time. At each relay it picks its next link (Network.next_hops: any link one hop
## closer, the least busy free one) and may only start it when the link lets it in (see
## LinkGate); otherwise it waits at the relay.
class Packet:
	var node: int # The network node it is at, or left on the current leg.
	var next: int = Network.NONE # The node the current leg leads to.
	var from: Vector2 # Where node stands.
	var to: Vector2 # Where next stands.
	var leg_travelled: float = 0.0
	var entered: bool = false # On a leg (let into its link).
	var target: int
	var cargo: Cargo
	var amount: float
	var source: String # Where goods for the core came from (RunState flow source).

	func _init(at_node: int, at: Vector2, to_target: int, carries: Cargo, carried: float, from_source: String) -> void:
		node = at_node
		from = at
		to = at
		target = to_target
		cargo = carries
		amount = carried
		source = from_source

	func arrived() -> bool:
		return node == target and not entered

	func position() -> Vector2:
		if not entered:
			return from
		return from.lerp(to, leg_travelled / maxf(from.distance_to(to), 0.001))


## Hands down what the buildings need: the run's wallet and where the core is.
## Keeps the layout's spacing mask for a [param world_size] map (see BuildingLayout.enable_mask).
func set_world_size(world_size: int) -> void:
	layout.enable_mask(world_size)


func setup(run_state: RunState, core_at: Vector2, core_radius: float) -> void:
	_run_state = run_state
	layout = BuildingLayout.new(core_at, core_radius + BuildingLayout.BODY * 0.5 + 1.0)
	layout.spacing = spacing
	network = Network.new(core_at, link_range)
	network.mesh_neighbors = mesh_neighbors
	_gate = LinkGate.new(link_capacity)
	if link_load_colors == null:
		link_load_colors = _default_load_colors()


## Applies an upgrade track (an UpgradeCatalog id) at [param level]; tracks that aren't about
## buildings or packets are ignored.
func apply_upgrade(track: int, level: int) -> void:
	var value: float = UpgradeCatalog.scale(track, level)
	match track:
		UpgradeCatalog.PACKET_SPEED:
			_speed_scale = value
		UpgradeCatalog.PACKET_SIZE:
			_size_scale = value
		UpgradeCatalog.PACKET_RATE:
			_rate_scale = value
		UpgradeCatalog.CORE_OUTPUT:
			_core_scale = value
		UpgradeCatalog.STORE_SIZE:
			_store_scale = value
		UpgradeCatalog.AMMO_EFFICIENCY:
			_ammo_scale = value
		UpgradeCatalog.MAGAZINE_SIZE:
			_magazine_scale = value
		UpgradeCatalog.GENERATOR_DESIGN:
			_generator_rise = UpgradeCatalog.generator_rise(level)
		UpgradeCatalog.LINK_CAPACITY:
			_capacity_scale = value
			_update_gate()
		UpgradeCatalog.LINK_RANGE:
			network.link_range = link_range * value
			_rebuild_network()
	var kind: int = UpgradeCatalog.kind_of(track)
	if kind >= 0 and not UpgradeCatalog.is_unlock(track):
		var scales: Vector3 = combat_scales(kind)
		scales[track - UpgradeCatalog.combat_track(kind, UpgradeCatalog.Stat.DAMAGE)] = value
		_combat_scales[kind] = scales




## Shots a turret of [param kind] holds, with the Magazine size upgrade; a refinery's fuel tank
## (0 for other buildings).
func magazine_of(kind: int) -> float:
	if kind == BuildingCatalog.REFINERY:
		return BuildingCatalog.MAGAZINES[kind]
	return BuildingCatalog.MAGAZINES[kind] * _magazine_scale if BuildingCatalog.is_turret(kind) else 0.0


## Rubble or ore one transmitter holds at most (each).
func store_size() -> float:
	return BuildingCatalog.MAGAZINES[BuildingCatalog.TRANSMITTER] * _store_scale


## Shots one build power of ammo gives a turret of [param kind] (with the Ammo efficiency upgrade);
## a refinery stores build power as it comes (one fuel each).
func shots_per_power(kind: int) -> float:
	if kind == BuildingCatalog.REFINERY:
		return BuildingCatalog.AMMO_PER_PACKET[kind]
	return BuildingCatalog.AMMO_PER_PACKET[kind] * _ammo_scale


## Rubble it costs to place a [param kind] now; [param extra] more generators counted as owned
## (to price several placed at once). Each generator costs more per generator owned (blueprints
## included); the Generator design upgrade lowers the rise.
func placement_cost(kind: int, extra: int = 0) -> int:
	var base: int = BuildingCatalog.RUBBLE_COSTS[kind]
	if kind != BuildingCatalog.GENERATOR:
		return base
	var owned: int = extra
	for slot: int in layout.slots():
		if layout.kind_of(slot) == BuildingCatalog.GENERATOR:
			owned += 1
	return roundi(base * pow(1.0 + _generator_rise, owned))


## Pays the placement cost in rubble and places the blueprint; returns its slot, or
## BuildingLayout.NO_BUILDING when the rubble isn't there.
func buy(at: Vector2, kind: int) -> int:
	var cost: int = placement_cost(kind)
	if not _run_state.spend(cost, ResourceCatalog.RUBBLE, "Buildings"):
		return BuildingLayout.NO_BUILDING
	var slot: int = place(at, kind)
	_paid[slot] = cost
	return slot


## Places a blueprint of [param kind] without charging for it (buy charges); it is built once
## its cost in build power arrives.
func place(at: Vector2, kind: int) -> int:
	var slot: int = layout.add(at, kind, BuildingCatalog.COSTS[kind])
	_build_since[slot] = _clock
	_power_in_flight[slot] = 0
	_rebuild_network()
	return slot


## Rubble selling [param slot] gives back: what its placement cost (nothing for a ruin whose
## rebuild isn't paid yet).
func refund_of(slot: int) -> int:
	return _paid.get(slot, 0) if layout.has(slot) and not _unpaid.has(slot) else 0


## Moves the buildings in [param slots] by [param offset] (built ones keep running and keep
## their ammo or stored rubble).
func move(slots: Array[int], offset: Vector2) -> void:
	for slot: int in slots:
		layout.move(slot, layout.position_of(slot) + offset)
		if layout.is_built(slot):
			_emit_built(slot) # Carries the stores and XP over.
	_rebuild_network()


## Removes [param slot] and returns its refund in rubble (see refund_of); the build power it
## received is lost.
func sell(slot: int) -> int:
	if not layout.has(slot):
		return 0
	var refund: int = refund_of(slot)
	if layout.is_built(slot):
		building_removed.emit(slot)
	layout.remove(slot)
	for record: Dictionary in [_build_since, _power_in_flight, _ammo, _ammo_in_flight, _ammo_since, _store,
			_xp, _charge, _ship_wait, _paid, _wear, _repair_in_flight, _repair_since, _ruined, _unpaid, _queue_turn,
			_element_shots, _aura_element, _refinery_element]:
		record.erase(slot)
	scheduler.forget(slot)
	_rebuild_network()
	return refund


## Flips a relay (Network.CORE or a built transmitter) between First come and Round robin.
func toggle_supply_mode(relay: int) -> void:
	if relay == Network.CORE or network.is_relay(relay):
		scheduler.toggle_mode(relay)


## Moves [param id] [param step] places in [param relay]'s connection order (negative:
## served earlier).
func move_connection(relay: int, id: int, step: int) -> void:
	scheduler.move_connection(relay, id, step, network)


func toggle_overdrive() -> void:
	overdrive = not overdrive
	_update_gate()


## Packets per second each link lets through now (upgrade and overdrive included).
func link_rate() -> float:
	return link_capacity * _capacity_scale * _boost()


func _update_gate() -> void:
	_gate.capacity = link_rate()


## Build power per second the core and connected generators make now (overdrive included).
func power_rate() -> float:
	return (core_power_rate * _core_scale + _generators().size() * generator_power_rate * _rate_scale) * _boost()


## Rubble burned per point of build power now: none, unless overdrive is on.
func rubble_cost_per_power() -> int:
	return overdrive_rubble_per_power if overdrive else 0


## Packets per second the core and connected generators can send now, together.
func packet_rate() -> float:
	return (core_packet_rate * _core_scale + _generators().size() * generator_packet_rate * _rate_scale) * _boost()


## The core has fallen: no more build power, ammo, repairs or shipping; packets on their way
## are lost.
func shut_down() -> void:
	_shut_down = true
	_packets.clear()
	queue_redraw()


## Build power still missing across every blueprint (ruins included).
func backlog() -> int:
	var total: int = 0
	for slot: int in layout.slots():
		total += layout.remaining(slot)
	return total


## Turrets that have wanted ammo for at least [param seconds]: the packets aren't keeping up
## (stored build power can sit full meanwhile, since the packet rate is the limit).
func ammo_waiting(seconds: float) -> int:
	var count: int = 0
	for slot: int in _ammo_since:
		if _clock - _ammo_since[slot] >= seconds:
			count += 1
	return count


## How busy the busiest network link has been lately, 0 (idle) to 1 (full); see LinkGate.load.
func busiest_link_load() -> float:
	var busiest: float = 0.0
	for link: PackedVector2Array in network.links():
		busiest = maxf(busiest, maxf(_gate.load(link[0], link[1], _clock), _gate.load(link[1], link[0], _clock)))
	return busiest


## The links between two relays (the core or connected transmitters) that have run at
## [param threshold] load or more lately (either direction), busiest first, each as its two end
## points. Links to other buildings are left out: only trunks can be doubled by another relay.
func full_relay_links(threshold: float) -> Array[PackedVector2Array]:
	var found: Array[PackedVector2Array] = []
	var loads: Array[float] = []
	for link: PackedVector2Array in network.links():
		var busy: float = maxf(_gate.load(link[0], link[1], _clock), _gate.load(link[1], link[0], _clock))
		if busy < threshold or not _is_relay_point(link[0]) or not _is_relay_point(link[1]):
			continue
		var at: int = loads.bsearch_custom(busy, func(a: float, b: float) -> bool: return a > b)
		loads.insert(at, busy)
		found.insert(at, link)
	return found


## A link's name for the log: its two ends ("Core - Transmitter #4").
func full_link_name(link: PackedVector2Array) -> String:
	return "%s - %s" % [_point_name(link[0]), _point_name(link[1])]


# Whether [param point] is where the core or a connected transmitter stands.
func _is_relay_point(point: Vector2) -> bool:
	if point == network.core_position:
		return true
	var slot: int = layout.slot_at(point)
	return slot != BuildingLayout.NO_BUILDING and network.is_relay(slot)


## Blueprints (and paid ruins) waiting for build power.
func build_waiting() -> int:
	return _build_since.size()


## Built generators linked to the network.
func generator_count() -> int:
	return _generators().size()


## Build power one packet carries (on average, with the packet size upgrade).
func power_per_packet() -> float:
	return _size_scale


## The network's measured state for the statistics window: built buildings per kind,
## blueprints, build power and packets per second, the link rate, packets in flight, the three
## request queues' lengths, the build power still missing and the [param limit] busiest links
## ({from, to (names), load 0-1, rate (packets per second the link takes)}), busiest first.
func network_stats(limit: int = 8) -> Dictionary:
	var built: Dictionary[int, int] = {}
	var blueprints: int = 0
	for slot: int in layout.slots():
		if layout.is_built(slot):
			var kind: int = layout.kind_of(slot)
			built[kind] = built.get(kind, 0) + 1
		else:
			blueprints += 1
	var queues: Array[Dictionary] = _queues()
	var links: Array[Dictionary] = []
	for link: PackedVector2Array in network.links():
		var busy: float = maxf(_gate.load(link[0], link[1], _clock), _gate.load(link[1], link[0], _clock))
		links.append({"from": _point_name(link[0]), "to": _point_name(link[1]), "load": busy,
			"rate": _gate.capacity_of(link[0], link[1])})
	links.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["load"] > b["load"])
	if links.size() > limit:
		links.resize(limit)
	return {"built": built, "blueprints": blueprints, "power_rate": power_rate(), "packet_rate": packet_rate(),
		"link_rate": link_rate(), "in_flight": _packets.size(),
		"queues": [queues[Queue.REPAIR].size(), queues[Queue.AMMO].size(), queues[Queue.BUILD].size()],
		"backlog": backlog(), "busiest": links}


# A network point's name: "Core", or the building there ("Transmitter #12").
func _point_name(point: Vector2) -> String:
	if point == network.core_position:
		return "Core"
	var slot: int = layout.slot_at(point)
	if slot == BuildingLayout.NO_BUILDING:
		return "?"
	return "%s #%d" % [BuildingCatalog.NAMES[layout.kind_of(slot)], slot]


## Every building in trouble, at most one problem each (the most urgent): [{slot, kind, at,
## problem}] with problem a [enum Problem]. For the exception markers and alerts; a scan of
## every building, so call it a few times a second at most.
func problems() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for slot: int in layout.slots():
		var problem: int = problem_of(slot)
		if problem >= 0:
			result.append({"slot": slot, "kind": layout.kind_of(slot), "at": layout.position_of(slot), "problem": problem})
	return result


## [param slot]'s most urgent [enum Problem], or -1.
func problem_of(slot: int) -> int:
	if _unpaid.has(slot):
		return Problem.RUIN
	if not network.is_linked(slot):
		return Problem.DISCONNECTED # A blueprint out of reach never gets built either.
	if not layout.is_built(slot):
		return -1
	if is_dark(slot):
		return Problem.DARK
	var kind: int = layout.kind_of(slot)
	if BuildingCatalog.uses_ammo(kind) and _ammo.get(slot, 0.0) < 1.0 and _ammo_in_flight.get(slot, 0.0) <= 0.0 \
			and _clock - _ammo_since.get(slot, _clock) >= AMMO_ALERT_SECONDS:
		return Problem.NO_AMMO
	if BuildingCatalog.has_store(kind):
		var held: Vector2 = _store.get(slot, Vector2.ZERO)
		if maxf(held.x, held.y) >= store_size():
			return Problem.STORE_FULL
	return -1


## A snapshot of [param slot] (or Network.CORE) for the UI, or null when there is no such
## building (sold). See BuildingInfo.
func info(slot: int) -> BuildingInfo:
	return _info(slot, _queues())


## Snapshots of several buildings at once (the request queues are only gathered once); sold
## slots are left out.
func infos(slots: Array[int]) -> Array[BuildingInfo]:
	var queues: Array[Dictionary] = _queues()
	var result: Array[BuildingInfo] = []
	for slot: int in slots:
		var one: BuildingInfo = _info(slot, queues)
		if one != null:
			result.append(one)
	return result


func _info(slot: int, queues: Array[Dictionary]) -> BuildingInfo:
	if slot == Network.CORE:
		return _core_info(queues)
	if not layout.has(slot):
		return null
	var kind: int = layout.kind_of(slot)
	var result: BuildingInfo = BuildingInfo.new()
	result.slot = slot
	result.kind = kind
	result.title = "%s #%d" % [BuildingCatalog.NAMES[kind], slot]
	result.description = BuildingCatalog.DESCRIPTIONS[kind]
	result.max_hp = BuildingCatalog.HP[kind]
	result.connected = network.is_linked(slot)
	result.build_cost = layout.cost_of(slot)
	result.build_progress = layout.progress_of(slot)
	if _unpaid.has(slot):
		result.state = BuildingInfo.State.RUIN_UNPAID
		result.rebuild_rubble = _paid.get(slot, 0)
	elif not layout.is_built(slot):
		result.state = BuildingInfo.State.REBUILDING if _ruined.has(slot) else BuildingInfo.State.BLUEPRINT
	else:
		result.state = BuildingInfo.State.BUILT
		result.hp = hp_of(slot)
		if is_dark(slot):
			result.dark_seconds = _dark_until[slot] - _clock
	for queue: int in Queue.size():
		if queues[queue].has(slot):
			result.waiting.append(QUEUE_NAMES[queue])
	if BuildingCatalog.is_turret(kind):
		_turret_info(slot, kind, result)
	elif kind == BuildingCatalog.REFINERY:
		result.has_element = true
		result.element = element_of(slot)
		result.title = "%s Refinery #%d" % [ElementCatalog.AMMO_NAMES[result.element], slot]
		result.has_ammo = true
		result.ammo = _ammo.get(slot, 0.0)
		result.magazine = magazine_of(kind)
	if BuildingCatalog.has_store(kind):
		result.has_store = true
		var held: Vector2 = _store.get(slot, Vector2.ZERO)
		result.store_rubble = held.x
		result.store_ore = held.y
		result.store_cap = store_size()
	if kind == BuildingCatalog.TRANSMITTER:
		result.has_level = true
		result.xp_unit = "packets relayed"
		result.xp = _xp.get(slot, 0.0)
		result.level = RelayLevels.level_of(result.xp)
		result.max_level = RelayLevels.MAX_LEVEL
		result.next_xp = RelayLevels.xp_for(result.level + 1) if result.level < result.max_level else 0.0
		if result.level > 0:
			result.level_bonus = "links +%d%%" % roundi((RelayLevels.capacity_scale(result.level) - 1.0) * 100.0)
	elif kind == BuildingCatalog.GENERATOR:
		result.has_output = true
		var working: bool = result.is_built() and result.connected and result.dark_seconds <= 0.0
		var pace: float = _rate_scale * _boost() if working else 0.0
		result.power_rate = generator_power_rate * pace
		result.packet_rate = generator_packet_rate * pace
	if network.is_relay(slot):
		_relay_info(slot, result, queues)
		if kind == BuildingCatalog.TRANSMITTER:
			result.link_rate *= RelayLevels.capacity_scale(result.level)
	return result


func _turret_info(slot: int, kind: int, result: BuildingInfo) -> void:
	result.has_ammo = true
	result.ammo = _ammo.get(slot, 0.0)
	result.magazine = magazine_of(kind)
	result.has_level = true
	result.xp_unit = "damage dealt"
	result.xp = _xp.get(slot, 0.0)
	result.level = TurretLevels.level_of(result.xp)
	result.max_level = TurretLevels.MAX_LEVEL
	result.next_xp = TurretLevels.xp_for(result.level + 1) if result.level < result.max_level else 0.0
	var level_damage: float = TurretLevels.damage_scale(result.level)
	var level_rate: float = TurretLevels.rate_scale(result.level)
	if result.level > 0:
		result.level_bonus = "damage +%d%%, fire rate +%d%%" % [roundi((level_damage - 1.0) * 100.0),
			roundi((level_rate - 1.0) * 100.0)]
	var scales: Vector3 = combat_scales(kind)
	result.has_combat = true
	result.damage_bonus = scales.x * level_damage - 1.0
	result.rate_bonus = scales.y * level_rate - 1.0
	result.reach_bonus = scales.z - 1.0
	result.dps = turret_dps(slot)
	result.reach = BuildingCatalog.RANGES[kind] * scales.z


## Rough damage per second of the turret in [param slot]: its kind's base DPS with the combat
## upgrades and its turret level (0 for anything else).
func turret_dps(slot: int) -> float:
	var kind: int = layout.kind_of(slot)
	if not BuildingCatalog.is_turret(kind):
		return 0.0
	var level: int = TurretLevels.level_of(_xp.get(slot, 0.0))
	var scales: Vector3 = combat_scales(kind)
	return BuildingCatalog.BASE_DPS[kind] * scales.x * scales.y * TurretLevels.damage_scale(level) * TurretLevels.rate_scale(level)


## The whole base's rough turret damage per second: turret_dps of every built turret (for the
## wave log, against WaveDirector.expected_dps).
func total_dps() -> float:
	var total: float = 0.0
	for slot: int in layout.slots():
		if layout.is_built(slot):
			total += turret_dps(slot)
	return total


## A turret kind's combat upgrade multipliers: (damage, fire rate, range).
func combat_scales(kind: int) -> Vector3:
	return _combat_scales.get(kind, Vector3.ONE)


func _core_info(queues: Array[Dictionary]) -> BuildingInfo:
	var result: BuildingInfo = BuildingInfo.new()
	result.slot = Network.CORE
	result.is_core = true
	result.title = "Core"
	result.description = "The heart of the base: makes build power and sends it out as packets with the generators"
	result.has_output = true
	result.power_rate = power_rate()
	result.packet_rate = packet_rate()
	result.has_overdrive = true
	result.overdrive = overdrive
	result.overdrive_note = "x%s output and packets, %d rubble per build power" % [_num(overdrive_boost), overdrive_rubble_per_power]
	for queue: Dictionary in queues:
		result.queue_counts.append(queue.size())
	_relay_info(Network.CORE, result, queues)
	return result


# A relay's supply mode and its connections, in serving order.
func _relay_info(relay: int, result: BuildingInfo, queues: Array[Dictionary]) -> void:
	result.is_relay = true
	result.supply_mode = SupplyScheduler.MODE_NAMES[scheduler.mode_of(relay)]
	result.link_rate = link_rate()
	var from: Vector2 = network.position_of(relay)
	for id: int in scheduler.connections(relay, network):
		var waiting: bool = false
		for queue: Dictionary in queues:
			waiting = waiting or queue.has(id)
		var to: Vector2 = layout.position_of(id)
		result.connections.append({
			"id": id,
			"kind": layout.kind_of(id),
			"title": "%s #%d" % [BuildingCatalog.NAMES[layout.kind_of(id)], id],
			"built": layout.is_built(id),
			"relays": network.children(id).size() if network.is_relay(id) else -1,
			"waiting": waiting,
			"load": maxf(_gate.load(from, to, _clock), _gate.load(to, from, _clock)),
		})


static func _num(value: float) -> String:
	return String.num(value, 1).trim_suffix(".0")


## Takes the turrets' ammo, the transmitters' stores and every building's wear as read from the
## GPU (see [signal GpuWorld.ammo_read]); buildings worn down to nothing become ruins.
func set_ammo_levels(levels: PackedVector4Array) -> void:
	for slot: int in _ammo:
		if slot < levels.size():
			_ammo[slot] = levels[slot].x
			_xp[slot] = levels[slot].z
	for slot: int in _store:
		if slot < levels.size():
			_store[slot] = Vector2(levels[slot].x, levels[slot].y)
	var wrecked: Array[int] = []
	for slot: int in _wear:
		if slot < levels.size():
			_wear[slot] = maxf(levels[slot].w, 0.0)
			if _wear[slot] >= BuildingCatalog.HP[layout.kind_of(slot)]:
				wrecked.append(slot)
	for slot: int in wrecked:
		ruin(slot)


## Takes each slot's element charges as read from the GPU (see
## [signal GpuWorld.element_shots_read]), then lets the refineries' auras top turrets up.
func set_element_shots(shots: PackedFloat32Array) -> void:
	for slot: int in _ammo:
		if slot < shots.size() and BuildingCatalog.is_turret(layout.kind_of(slot)):
			_element_shots[slot] = shots[slot]
	_feed_auras()


## The element the refinery in [param slot] makes (ElementCatalog id).
func element_of(slot: int) -> int:
	return _refinery_element.get(slot, BuildingCatalog.REFINERY_ELEMENT)


## Sets the element the refinery in [param slot] makes (one of ElementCatalog.AMMO); returns
## whether it changed. Turrets in its aura switch at the next feed (their charges carry over).
func set_refinery_element(slot: int, element: int) -> bool:
	if not layout.has(slot) or layout.kind_of(slot) != BuildingCatalog.REFINERY \
			or not ElementCatalog.AMMO.has(element) or element_of(slot) == element:
		return false
	_refinery_element[slot] = element
	return true


## Refinery auras (user, 2026-12-21; DESIGN.md "Step 3"): every built turret within
## BuildingCatalog.REFINERY_AURA of a working refinery (built, connected, not dark) fires the
## element of the nearest one (each refinery's own, see element_of); below half its reserve
## (element_reserve_power) it gets charges from the nearest such refinery of that element with
## fuel, which pays one fuel (one build power) per build power's worth of the turret's shots. A
## turret out of every aura keeps what charges it has; then it fires plain.
func _feed_auras() -> void:
	var refineries: Array[int] = []
	for slot: int in _ammo:
		if layout.kind_of(slot) == BuildingCatalog.REFINERY and layout.is_built(slot) \
				and network.is_linked(slot) and not is_dark(slot):
			refineries.append(slot)
	if refineries.is_empty():
		return
	var reach_sq: float = BuildingCatalog.REFINERY_AURA * BuildingCatalog.REFINERY_AURA
	for slot: int in _ammo:
		var kind: int = layout.kind_of(slot)
		if not BuildingCatalog.is_turret(kind) or not layout.is_built(slot):
			continue
		var at: Vector2 = layout.position_of(slot)
		var element: int = ElementCatalog.NONE
		var nearest_sq: float = INF
		for refinery: int in refineries:
			var d_sq: float = at.distance_squared_to(layout.position_of(refinery))
			if d_sq <= reach_sq and d_sq < nearest_sq:
				nearest_sq = d_sq
				element = element_of(refinery)
		if element == ElementCatalog.NONE:
			continue
		if _aura_element.get(slot, ElementCatalog.NONE) != element:
			_aura_element[slot] = element
			element_changed.emit(slot, element)
		var source: int = BuildingLayout.NO_BUILDING
		var best_sq: float = INF
		for refinery: int in refineries:
			var d_sq: float = at.distance_squared_to(layout.position_of(refinery))
			if d_sq <= reach_sq and d_sq < best_sq and _ammo[refinery] > 0.0 \
					and element_of(refinery) == element:
				best_sq = d_sq
				source = refinery
		if source == BuildingLayout.NO_BUILDING:
			continue
		var per_power: float = shots_per_power(kind)
		var reserve: float = element_reserve_power * per_power
		var held: float = _element_shots.get(slot, 0.0)
		if held >= reserve * 0.5:
			continue
		var fuel: float = minf((reserve - held) / per_power, _ammo[source])
		_ammo[source] -= fuel
		ammo_delivered.emit(source, -fuel, 0.0)
		_element_shots[slot] = held + fuel * per_power
		element_delivered.emit(slot, fuel * per_power)


## The element charges the turret in [param slot] holds (as last read, plus charges sent since).
func element_shots_of(slot: int) -> float:
	return _element_shots.get(slot, 0.0)


## Takes the GPU's dark seconds per slot (an electric enemy's EMP), read with the ammo.
func set_dark(seconds: PackedFloat32Array) -> void:
	for slot: int in _dark_until.keys():
		if _dark_until[slot] <= _clock:
			_dark_until.erase(slot)
	for slot: int in seconds.size():
		if seconds[slot] > 0.0 and layout.has(slot) and layout.is_built(slot):
			_dark_until[slot] = _clock + seconds[slot]


## True while [param slot] is knocked out by an EMP.
func is_dark(slot: int) -> bool:
	return _dark_until.get(slot, -1.0) > _clock


## HP a built building has left (0 for blueprints).
func hp_of(slot: int) -> float:
	if not _wear.has(slot):
		return 0.0
	return maxf(BuildingCatalog.HP[layout.kind_of(slot)] - _wear[slot], 0.0)


func is_ruin(slot: int) -> bool:
	return _ruined.has(slot)


## Enemies wrecked [param slot]: it becomes a ruin, a blueprint again with no progress, which
## rebuilds like any blueprint once its placement rubble is paid again (now if the rubble is
## there, otherwise as soon as it is). Ammo, stores and wear are lost; XP is kept.
func ruin(slot: int) -> void:
	if not layout.is_built(slot):
		return
	building_removed.emit(slot)
	layout.ruin(slot)
	for record: Dictionary in [_ammo, _ammo_in_flight, _ammo_since, _store, _charge, _ship_wait, _wear,
			_repair_in_flight, _repair_since, _dark_until, _element_shots, _aura_element]:
		record.erase(slot)
	_ruined[slot] = true
	_build_since[slot] = _clock
	_power_in_flight[slot] = 0
	if not _run_state.spend(_paid.get(slot, 0), ResourceCatalog.RUBBLE, "Rebuilding"):
		_unpaid[slot] = true
	if layout.kind_of(slot) == BuildingCatalog.TRANSMITTER:
		_rebuild_network() # A wrecked transmitter stops relaying (others change nothing there).
	building_ruined.emit(slot)


func _process(delta: float) -> void:
	if _shut_down:
		return
	# Timed in parts so a spike names the step (FrameCosts: buildings_requests, _dispatch, ...).
	var cost_start: int = Time.get_ticks_usec()
	_clock += delta
	_pay_ruins()
	_update_ammo_requests()
	_update_repair_requests()
	FrameCosts.add(&"buildings_requests", cost_start)
	cost_start = Time.get_ticks_usec()
	_produce(delta)
	_dispatch(Network.CORE, Network.CORE, core_packet_rate * _core_scale * _boost(), delta)
	for slot: int in _generators():
		_dispatch(slot, network.relay_of(slot), generator_packet_rate * _rate_scale * _boost(), delta)
	_frame_queues.clear()
	FrameCosts.add(&"buildings_dispatch", cost_start)
	cost_start = Time.get_ticks_usec()
	_ship_stores(delta)
	FrameCosts.add(&"buildings_stores", cost_start)
	cost_start = Time.get_ticks_usec()
	_move_packets(delta)
	queue_redraw()
	FrameCosts.add(&"buildings_packets", cost_start)


# A turret wants ammo while a whole packet would still fit; it keeps its place in line from
# the moment it started wanting.
func _update_ammo_requests() -> void:
	for slot: int in _ammo:
		var kind: int = layout.kind_of(slot)
		var room: float = magazine_of(kind) - _ammo[slot] - _ammo_in_flight.get(slot, 0.0)
		if room >= shots_per_power(kind):
			if not _ammo_since.has(slot):
				_ammo_since[slot] = _clock
		else:
			_ammo_since.erase(slot)


# A damaged building wants repairs while it has a whole point of wear not yet covered by
# repairs on their way.
func _update_repair_requests() -> void:
	for slot: int in _wear:
		if _wear[slot] - _repair_in_flight.get(slot, 0.0) >= 1.0:
			if not _repair_since.has(slot):
				_repair_since[slot] = _clock
		else:
			_repair_since.erase(slot)


# Ruins whose rebuild couldn't be paid try again, oldest first.
func _pay_ruins() -> void:
	if _unpaid.is_empty():
		return
	var waiting: Array[int] = []
	waiting.assign(_unpaid.keys())
	waiting.sort_custom(func(a: int, b: int) -> bool: return _build_since[a] < _build_since[b])
	for slot: int in waiting:
		if not _run_state.spend(_paid.get(slot, 0), ResourceCatalog.RUBBLE, "Rebuilding"):
			return
		_unpaid.erase(slot)


# The core and connected generators burn rubble into the build power pool until it is full.
func _produce(delta: float) -> void:
	_production_charge += power_rate() * delta
	var points: int = floori(_production_charge)
	if points <= 0:
		return
	var cost: int = rubble_cost_per_power()
	var made: int = mini(points, _run_state.room_for(ResourceCatalog.POWER))
	if cost > 0:
		made = mini(made, floori(_run_state.amount_of(ResourceCatalog.RUBBLE) / float(cost)))
	if made > 0:
		if cost > 0:
			_run_state.spend(made * cost, ResourceCatalog.RUBBLE, "Overdrive")
		_run_state.add(ResourceCatalog.POWER, made, "Core and generators")
	_production_charge = minf(_production_charge - made, 1.0) # Full or out of rubble: don't bank more.


# [param source] (the core or a generator) sends packets out of the pool at [param rate]: it
# serves the three request queues in turn (repair, ammo, construction), and within a queue
# whoever [param branch]'s relay picks first (a generator: its own branch, then anywhere).
func _dispatch(source: int, branch: int, rate: float, delta: float) -> void:
	if _ammo_since.is_empty() and _repair_since.is_empty() and _build_since.is_empty():
		_charge[source] = 0.0 # Nothing wanted: don't bank packets.
		return
	_charge[source] = _charge.get(source, 0.0) + rate * delta
	if _charge[source] < 1.0:
		return # No packet due yet: skip building the queues (80 generators did it every frame).
	if _run_state.amount_of(ResourceCatalog.POWER) < 1 or not _exit_free(source):
		_charge[source] = 1.0 # Pool empty or its one way out full: wait, without picking anyone.
		return
	var queues: Array[SupplyQueue] = _shared_queues()
	if queues[Queue.REPAIR].is_empty() and queues[Queue.AMMO].is_empty() and queues[Queue.BUILD].is_empty():
		_charge[source] = 0.0 # Everything wanted is already on its way.
		return
	# Targets this source can't reach right now (no route, or their first link is full): left
	# out for its turn so one jammed branch doesn't hold up the others, then put back.
	var blocked: Dictionary[int, bool] = {}
	_send_due(source, branch, queues, blocked)
	for slot: int in blocked:
		_requeue(slot, queues)


# The packets [param source] has due, one at a time, while the pool lasts.
func _send_due(source: int, branch: int, queues: Array[SupplyQueue], blocked: Dictionary[int, bool]) -> void:
	while _charge[source] >= 1.0:
		if _run_state.amount_of(ResourceCatalog.POWER) < 1:
			_charge[source] = 1.0 # Pool empty: wait.
			return
		var served: int = -1
		var first: int = _queue_turn.get(source, 0)
		for step: int in Queue.size():
			var queue: int = (first + step) % Queue.size()
			if _serve_queue(source, branch, queue, queues, blocked):
				served = queue
				break
		if served < 0:
			_charge[source] = 1.0 if not blocked.is_empty() else 0.0 # Ready again once a link frees.
			return
		_queue_turn[source] = (served + 1) % Queue.size()
		_charge[source] -= 1.0
		_requeue(_last_target, queues)


# This frame's request queues (Queue order, then BUILD_RELAYS), built for the first source with
# a packet due and shared by the rest: building them per source was O(requests) for each of
# ~50 generators.
func _shared_queues() -> Array[SupplyQueue]:
	if _frame_queues.is_empty():
		var dicts: Array[Dictionary] = _queues()
		var relays: Dictionary[int, float] = {}
		for slot: int in dicts[Queue.BUILD]:
			if layout.kind_of(slot) == BuildingCatalog.TRANSMITTER:
				relays[slot] = dicts[Queue.BUILD][slot]
		for dict: Dictionary[int, float] in dicts:
			_frame_queues.append(SupplyQueue.new(dict))
		_frame_queues.append(SupplyQueue.new(relays))
	return _frame_queues


# Whether a packet could leave [param source] at all now. A generator leaves only by its own
# relay; the core has a first link per neighbor (checked per target in _block_behind).
func _exit_free(source: int) -> bool:
	if network.is_relay(source):
		return true
	var relay: int = network.relay_of(source)
	return relay != Network.NONE and _can_enter(network.position_of(source), network.position_of(relay))


# Sends one packet to queue [param queue]'s pick; false if nobody in it can be reached now
# (those found blocked are added to [param blocked] and dropped from every queue).
# Construction serves transmitter blueprints first (user, 2026-12-16): the chain grows before
# what will hang off it, and what lies beyond a relay can't be supplied until it stands.
func _serve_queue(source: int, branch: int, queue: int, queues: Array[SupplyQueue], blocked: Dictionary[int, bool]) -> bool:
	if queue == Queue.BUILD and _serve_from(source, branch, queues[BUILD_RELAYS], queue, queues, blocked):
		return true
	return _serve_from(source, branch, queues[queue], queue, queues, blocked)


# Sends one packet for queue [param queue] to the pick among [param waiting] (that queue or
# part of it).
func _serve_from(source: int, branch: int, waiting: SupplyQueue, queue: int, queues: Array[SupplyQueue],
		blocked: Dictionary[int, bool]) -> bool:
	while not waiting.is_empty():
		var target: int = waiting.pick(branch, scheduler, network)
		if target == Network.NONE and branch != Network.CORE:
			target = waiting.pick(Network.CORE, scheduler, network)
		if target == Network.NONE:
			return false
		var units: int = mini(_units_for(target, queue), _run_state.amount_of(ResourceCatalog.POWER))
		if _send(source, target, units, queue):
			_last_target = target
			return true
		_block_behind(source, target, waiting, queues, blocked)
	return false


# The request queues, indexed by Queue: slot -> since when it has waited.
func _queues() -> Array[Dictionary]:
	var build: Dictionary[int, float] = {}
	for slot: int in _build_since:
		if _wants_power(slot):
			build[slot] = _build_since[slot]
	var ammo: Dictionary[int, float] = _ammo_since.duplicate()
	var repair: Dictionary[int, float] = _repair_since.duplicate()
	return [repair, ammo, build]


func _wants_power(slot: int) -> bool:
	return not _unpaid.has(slot) and layout.remaining(slot) > _power_in_flight.get(slot, 0)


# Puts [param slot] back in or takes it out of each queue by what it still needs (after a
# packet went to it, or at the end of a source's turn for those it found blocked).
func _requeue(slot: int, queues: Array[SupplyQueue]) -> void:
	var wants: Array[bool] = [_repair_since.has(slot), _ammo_since.has(slot),
			_build_since.has(slot) and _wants_power(slot)]
	var since: Array[float] = [_repair_since.get(slot, 0.0), _ammo_since.get(slot, 0.0), _build_since.get(slot, 0.0)]
	for queue: int in Queue.size():
		if wants[queue]:
			queues[queue].put(slot, since[queue])
		else:
			queues[queue].erase(slot)
	if wants[Queue.BUILD] and layout.kind_of(slot) == BuildingCatalog.TRANSMITTER:
		queues[BUILD_RELAYS].put(slot, since[Queue.BUILD])
	else:
		queues[BUILD_RELAYS].erase(slot)


# Marks [param target] blocked for [param source], with every other slot in [param waiting]
# that can't set out from [param source] now either (no free first link toward it), and drops
# them from every queue.
func _block_behind(source: int, target: int, waiting: SupplyQueue, queues: Array[SupplyQueue],
		blocked: Dictionary[int, bool]) -> void:
	var stuck: Array[int] = [target]
	if not _exit_free(source):
		stuck.assign(waiting.waiting.keys()) # Its one way out is full: nothing leaves.
	else:
		var from: Vector2 = network.position_of(source)
		var free: Dictionary[int, bool] = {} # First hop -> whether its link has room (asked once).
		for slot: int in waiting.waiting:
			if slot == target:
				continue
			var leaves: bool = false
			for choice: int in network.next_hops(source, slot):
				if not free.has(choice):
					free[choice] = _can_enter(from, network.position_of(choice))
				if free[choice]:
					leaves = true
					break
			if not leaves:
				stuck.append(slot)
	for slot: int in stuck:
		blocked[slot] = true
		for queue: SupplyQueue in queues:
			queue.erase(slot)


# Everything that needs a packet now in any queue, with since when (blueprints, ruins whose
# rubble is paid, damaged buildings and turrets wanting ammo).
func _waiting() -> Dictionary[int, float]:
	var waiting: Dictionary[int, float] = {}
	for queue: Dictionary in _queues():
		for slot: int in queue:
			waiting[slot] = minf(waiting.get(slot, INF), queue[slot])
	return waiting


# Built generators linked to the network.
func _generators() -> Array[int]:
	var result: Array[int] = []
	for slot: int in layout.slots():
		if layout.kind_of(slot) == BuildingCatalog.GENERATOR and layout.is_built(slot) and network.is_linked(slot) \
				and not is_dark(slot):
			result.append(slot)
	return result


func _boost() -> float:
	return overdrive_boost if overdrive else 1.0


# Connected transmitters ship their stores to the core, ore first: a full packet as soon as
# there is one, a part load only after store_ship_wait, so link slots carry full loads.
# Shipped goods leave the store at once (a negative delivery on the GPU), so they are never
# counted twice.
func _ship_stores(delta: float) -> void:
	var per_packet: float = BuildingCatalog.AMMO_PER_PACKET[BuildingCatalog.TRANSMITTER]
	for slot: int in _store:
		var held: Vector2 = _store[slot]
		if not network.is_linked(slot) or is_dark(slot) or (held.x < 1.0 and held.y < 1.0):
			_charge[slot] = 0.0
			_ship_wait[slot] = 0.0
			continue
		_ship_wait[slot] = _ship_wait.get(slot, 0.0) + delta
		# Capped so a waiting transmitter doesn't save up a burst of packets.
		_charge[slot] = minf(_charge.get(slot, 0.0) + store_ship_rate * _rate_scale * _boost() * delta, 2.0)
		while _charge[slot] >= 1.0:
			var units: int = _wanted_units()
			var full: float = per_packet * units
			var waited: bool = _ship_wait[slot] >= store_ship_wait
			var ships_ore: bool = _store[slot].y >= full or (waited and _store[slot].y >= 1.0)
			if not ships_ore and not (_store[slot].x >= full or (waited and _store[slot].x >= 1.0)):
				break # Nothing full yet: keep filling.
			var amount: float = minf(floorf(_store[slot].y if ships_ore else _store[slot].x), full)
			if not _launch(slot, Network.CORE, Cargo.ORE if ships_ore else Cargo.RUBBLE, amount, "Transmitters"):
				_charge[slot] = 1.0 # No route or the first link is full: wait.
				break
			_use_units(units)
			var taken: Vector2 = Vector2(0.0, amount) if ships_ore else Vector2(amount, 0.0)
			_store[slot] -= taken
			ammo_delivered.emit(slot, -taken.x, -taken.y)
			_charge[slot] -= 1.0
			if amount < full:
				_ship_wait[slot] = 0.0 # A part load went: the next one waits again.


# Build power the next packet to [param target] carries for [param queue] (-1: what it needs
# first): the packet size upgrade, capped at what the target still needs (a turret: room in its
# magazine, in build power's worth of shots).
func _units_for(target: int, queue: int = -1) -> int:
	var units: int = _wanted_units()
	if queue < 0:
		queue = _queue_of(target)
	if queue == Queue.REPAIR:
		var missing: float = _wear[target] - _repair_in_flight.get(target, 0.0)
		units = mini(units, ceili(missing / repair_per_power))
	elif queue == Queue.AMMO:
		var kind: int = layout.kind_of(target)
		var room: float = magazine_of(kind) - _ammo.get(target, 0.0) - _ammo_in_flight.get(target, 0.0)
		units = mini(units, floori(room / shots_per_power(kind)))
	else:
		units = mini(units, layout.remaining(target) - _power_in_flight.get(target, 0))
	return maxi(units, 1)


# Whole loads a packet would carry now (1 at the base size).
func _wanted_units() -> int:
	return maxi(floori(_size_carry + _size_scale), 1)


# Books a sent packet's loads against the packet size, carrying the fraction over.
func _use_units(units: int) -> void:
	_size_carry = clampf(_size_carry + _size_scale - units, 0.0, 0.999)


# The queue a packet to [param target] would serve when no queue is named: repair, then ammo.
func _queue_of(target: int) -> int:
	if _wants_repair(target):
		return Queue.REPAIR
	return Queue.AMMO if _wants_ammo(target) else Queue.BUILD


# A built turret (its build power becomes shots); otherwise a blueprint.
func _wants_ammo(target: int) -> bool:
	return _ammo.has(target)


# A damaged building: repairs go before ammo.
func _wants_repair(target: int) -> bool:
	return _repair_since.has(target)


# Starts a packet of [param units] build power from [param source] to [param target] for
# [param queue] (-1: what it needs first), out of the pool; false if there is no route or the
# first link is full.
func _send(source: int, target: int, units: int, queue: int = -1) -> bool:
	if queue < 0:
		queue = _queue_of(target)
	if queue == Queue.REPAIR:
		if not _launch(source, target, Cargo.REPAIR, float(units), ""):
			return false
		_run_state.spend(units, ResourceCatalog.POWER, "Repair")
		_use_units(units)
		scheduler.served(target, network)
		_repair_in_flight[target] = _repair_in_flight.get(target, 0.0) + units * repair_per_power
		_repair_since.erase(target) # Back in line only if it still needs more after this one.
		repair_sent.emit(units)
		return true
	var is_ammo: bool = queue == Queue.AMMO
	if not _launch(source, target, Cargo.AMMO if is_ammo else Cargo.POWER, float(units), ""):
		return false
	_run_state.spend(units, ResourceCatalog.POWER, "Ammo" if is_ammo else "Construction")
	_use_units(units)
	scheduler.served(target, network)
	if is_ammo:
		var shots: float = units * shots_per_power(layout.kind_of(target))
		_ammo_in_flight[target] = _ammo_in_flight.get(target, 0.0) + shots
		_ammo_since.erase(target) # Back in line only if it still wants more after this one.
		ammo_sent.emit(layout.kind_of(target), units)
	else:
		_power_in_flight[target] += units
	return true


# Sends a packet from [param start] (the core or a linked building) toward [param target] if
# one of its first links lets it in now; false otherwise (also when there is no way).
func _launch(start: int, target: int, cargo: Cargo, amount: float, source: String) -> bool:
	var packet: Packet = Packet.new(start, network.position_of(start), target, cargo, amount, source)
	if _step(packet) != Step.MOVED:
		return false
	_packets.append(packet)
	return true


# Puts [param packet], standing at its node, on its next leg: of the links one hop closer to its
# target, the least busy one that lets it in now. WAITING when all of them are full (or dark),
# LOST when its target can't be reached from here any more.
func _step(packet: Packet) -> Step:
	var choices: Array[int] = network.next_hops(packet.node, packet.target)
	if choices.is_empty():
		return Step.LOST
	var best: int = Network.NONE
	var best_load: float = INF
	for choice: int in choices:
		var at: Vector2 = network.position_of(choice)
		if not _can_enter(packet.from, at):
			continue
		var busy: float = _gate.load(packet.from, at, _clock)
		if busy < best_load:
			best = choice
			best_load = busy
	if best == Network.NONE:
		return Step.WAITING
	var to: Vector2 = network.position_of(best)
	_enter(packet.from, to)
	packet.next = best
	packet.to = to
	packet.entered = true
	return Step.MOVED


# Whether a packet could start the link from [param from] to [param to] now.
func _can_enter(from: Vector2, to: Vector2) -> bool:
	return _gate.is_free(from, to, _clock) and not _relay_dark(from) and not _relay_dark(to)


# Whether a packet from [param source] to [param target] could set out now: some first link
# toward it is free.
func _can_leave(source: int, target: int) -> bool:
	var from: Vector2 = network.position_of(source)
	for choice: int in network.next_hops(source, target):
		if _can_enter(from, network.position_of(choice)):
			return true
	return false


# Lets a packet into the link from [param from] to [param to] if it has room; a transmitter at
# either end earns 1 XP for it (RelayLevels).
func _enter(from: Vector2, to: Vector2) -> bool:
	if _relay_dark(from) or _relay_dark(to):
		return false # A dark transmitter (EMP) lets nothing through: its branch is cut.
	if not _gate.try_enter(from, to, _clock):
		return false
	_credit_relay(from)
	_credit_relay(to)
	return true


func _relay_dark(point: Vector2) -> bool:
	return not _dark_until.is_empty() and is_dark(_relay_at.get(point, BuildingLayout.NO_BUILDING))


func _credit_relay(point: Vector2) -> void:
	var slot: int = _relay_at.get(point, BuildingLayout.NO_BUILDING)
	if slot == BuildingLayout.NO_BUILDING:
		return
	var before: int = level_of(slot)
	_xp[slot] = _xp.get(slot, 0.0) + 1.0
	var after: int = level_of(slot)
	if after != before:
		_gate.set_node_scale(point, RelayLevels.capacity_scale(after))


# Rebuilds the network after buildings changed, and the transmitter lookup and link widths
# that hang on their positions.
func _rebuild_network() -> void:
	var cost_start: int = Time.get_ticks_usec()
	network.rebuild(layout)
	_relay_at.clear()
	_gate.clear_node_scales()
	for slot: int in layout.slots():
		if layout.kind_of(slot) == BuildingCatalog.TRANSMITTER and layout.is_built(slot):
			var at: Vector2 = layout.position_of(slot)
			_relay_at[at] = slot
			_gate.set_node_scale(at, RelayLevels.capacity_scale(level_of(slot)))
	FrameCosts.add(&"network", cost_start)
	# Timed apart: run 17 read 40-250 ms of "network" at 400-670 buildings, and with thousands
	# of packets in flight the reroute check may be the bigger half.
	var reroute_start: int = Time.get_ticks_usec()
	_reroute_packets()
	FrameCosts.add(&"reroute", reroute_start)


# After the network changed: a packet on a link that is gone, or waiting at a relay that is
# gone (or moved), is lost at once (its target asks again for what it carried; goods for the
# core are lost with it). The rest pick their way afresh at their next relay.
func _reroute_packets() -> void:
	var lost: Array[Packet] = []
	for packet: Packet in _packets:
		if packet.entered:
			if not network.has_link(packet.from, packet.to):
				lost.append(packet) # Its link vanished under it.
		elif not network.is_relay(packet.node) or network.position_of(packet.node) != packet.from:
			lost.append(packet) # Its relay is gone.
	_lose(lost)


func _lose(lost: Array[Packet]) -> void:
	for packet: Packet in lost:
		_packets.erase(packet)
		_forget_in_flight(packet)


# A lost packet no longer counts as on its way, so its target asks again.
func _forget_in_flight(packet: Packet) -> void:
	var slot: int = packet.target
	match packet.cargo:
		Cargo.POWER:
			if _power_in_flight.has(slot):
				_power_in_flight[slot] = maxi(_power_in_flight[slot] - int(packet.amount), 0)
		Cargo.AMMO:
			if _ammo_in_flight.has(slot):
				var shots: float = packet.amount * shots_per_power(layout.kind_of(slot))
				_ammo_in_flight[slot] = maxf(_ammo_in_flight[slot] - shots, 0.0)
		Cargo.REPAIR:
			if _repair_in_flight.has(slot):
				_repair_in_flight[slot] = maxf(_repair_in_flight[slot] - packet.amount * repair_per_power, 0.0)


func _move_packets(delta: float) -> void:
	var arrived: Array[Packet] = []
	var lost: Array[Packet] = []
	var step: float = packet_speed * _speed_scale * delta
	for packet: Packet in _by_priority():
		var left: float = step
		while left > 0.0 and not packet.arrived():
			if not packet.entered:
				var stepped: Step = _step(packet)
				if stepped == Step.LOST:
					lost.append(packet) # No way on from this relay any more.
				if stepped != Step.MOVED:
					break # Every next link is full: wait at this relay.
			var rest: float = packet.from.distance_to(packet.to) - packet.leg_travelled
			if left < rest:
				packet.leg_travelled += left
				left = 0.0
			else:
				left -= rest
				packet.node = packet.next
				packet.from = packet.to
				packet.leg_travelled = 0.0
				packet.entered = false
		if packet.arrived():
			arrived.append(packet)
	_lose(lost)
	if Engine.get_process_frames() % 120 == 0:
		_gate.forget_idle(_clock)
	for packet: Packet in arrived:
		_packets.erase(packet)
		match packet.cargo:
			Cargo.AMMO:
				_deliver_ammo(packet.target, packet.amount)
			Cargo.POWER:
				_deliver_power(packet.target, int(packet.amount))
			Cargo.RUBBLE:
				_run_state.add(ResourceCatalog.RUBBLE, int(packet.amount), packet.source)
			Cargo.ORE:
				_run_state.add(ResourceCatalog.ORE, int(packet.amount), packet.source)
			Cargo.REPAIR:
				_deliver_repair(packet.target, packet.amount)


# Packets in the order they may take a free link slot: repairs and ammo first, so at a relay
# waiting for a full link they go ahead of construction and goods heading home; otherwise
# in the order they were sent.
func _by_priority() -> Array[Packet]:
	var first: Array[Packet] = []
	var rest: Array[Packet] = []
	for packet: Packet in _packets:
		if packet.cargo == Cargo.AMMO or packet.cargo == Cargo.REPAIR:
			first.append(packet)
		else:
			rest.append(packet)
	first.append_array(rest)
	return first


## Test helper (scenario tests, MCP): finishes [param slot]'s construction at once, as if the
## last build power arrived. A turret is built empty and asks for ammo as usual.
func debug_complete(slot: int) -> void:
	if layout.has(slot) and not layout.is_built(slot):
		_deliver_power(slot, layout.remaining(slot))


func _deliver_power(slot: int, amount: int) -> void:
	if not layout.has(slot) or not _power_in_flight.has(slot):
		return # Sold while the packet was on its way: the power is lost.
	_power_in_flight[slot] = maxi(_power_in_flight[slot] - amount, 0)
	if layout.add_progress(slot, amount):
		_build_since.erase(slot)
		_power_in_flight.erase(slot)
		_ruined.erase(slot)
		_wear[slot] = 0.0
		if BuildingCatalog.uses_ammo(layout.kind_of(slot)):
			_ammo[slot] = 0.0 # Built empty: it asks for ammo (a refinery: fuel) next.
			if BuildingCatalog.is_turret(layout.kind_of(slot)) and not _xp.has(slot):
				_xp[slot] = 0.0 # A rebuilt ruin keeps its XP.
		elif BuildingCatalog.has_store(layout.kind_of(slot)):
			_store[slot] = Vector2.ZERO
		_emit_built(slot)
		if layout.kind_of(slot) == BuildingCatalog.TRANSMITTER:
			_rebuild_network() # A finished transmitter extends the network; nothing else does.


# Build power reaching a damaged building takes wear off it.
func _deliver_repair(slot: int, power: float) -> void:
	if not _wear.has(slot):
		return # Sold or wrecked while the packet was on its way: the power is lost.
	var hp: float = power * repair_per_power
	_repair_in_flight[slot] = maxf(_repair_in_flight.get(slot, 0.0) - hp, 0.0)
	var mended: float = minf(hp, _wear[slot])
	_wear[slot] -= mended
	if mended > 0.0:
		repaired.emit(slot, mended)


# Build power reaching a turret becomes shots on the spot.
func _deliver_ammo(slot: int, power: float) -> void:
	if not _ammo.has(slot):
		return # Sold while the packet was on its way.
	var shots: float = power * shots_per_power(layout.kind_of(slot))
	_ammo_in_flight[slot] = maxf(_ammo_in_flight.get(slot, 0.0) - shots, 0.0)
	_ammo[slot] = minf(_ammo[slot] + shots, magazine_of(layout.kind_of(slot)))
	ammo_delivered.emit(slot, shots, 0.0)


# Hands a built building to the GPU world with what it holds.
func _emit_built(slot: int) -> void:
	var held: Vector2 = _store.get(slot, Vector2(_ammo.get(slot, 0.0), 0.0))
	building_built.emit(slot, layout.position_of(slot), layout.kind_of(slot), held.x, held.y,
		_xp.get(slot, 0.0), _wear.get(slot, 0.0))


## A turret's level (TurretLevels) or a transmitter's (RelayLevels); 0 for anything else.
func level_of(slot: int) -> int:
	if layout.has(slot) and layout.kind_of(slot) == BuildingCatalog.TRANSMITTER:
		return RelayLevels.level_of(_xp.get(slot, 0.0))
	return TurretLevels.level_of(_xp.get(slot, 0.0))


func _draw() -> void:
	var cost_start: int = Time.get_ticks_usec()
	_draw_network()
	FrameCosts.add(&"buildings_draw", cost_start)


func _draw_network() -> void:
	# Links colored by how busy they are (the busier direction counts); a link at a dark
	# transmitter is cut and drawn faint. Busy links glow: soft wide halos first, so the
	# lines stay crisp on top.
	var links: Array[PackedVector2Array] = network.links()
	var loads: PackedFloat32Array = PackedFloat32Array()
	for link: PackedVector2Array in links:
		var busy: float = maxf(_gate.load(link[0], link[1], _clock), _gate.load(link[1], link[0], _clock))
		if _relay_dark(link[0]) or _relay_dark(link[1]):
			busy = -1.0
		loads.append(busy)
	# The same day and night: the links are drawn over the lit world, so a night boost piled up
	# into a haze over a big network (user, 2026-12-22).
	var glow: float = link_glow * 0.5
	for i: int in links.size():
		var flow: float = minf(loads[i] * 2.0, 1.0)
		if flow <= 0.0 or glow <= 0.0:
			continue
		var halo: Color = link_load_colors.sample(loads[i])
		for layer: int in 2:
			var share: float = 1.0 if layer == 0 else 0.5
			halo.a = glow * flow * (0.35 if layer == 0 else 0.6)
			draw_line(links[i][0], links[i][1], halo, link_glow_width * share * lerpf(0.5, 1.0, flow))
	for i: int in links.size():
		var busy: float = maxf(loads[i], 0.0)
		var color: Color = link_load_colors.sample(busy)
		color.a = lerpf(0.3, 0.9, minf(busy * 4.0, 1.0))
		if loads[i] < 0.0:
			color = DARK_LINK_COLOR
		draw_line(links[i][0], links[i][1], color, 0.25 + 0.15 * busy)
	for slot: int in _build_since:
		var at: Vector2 = layout.position_of(slot)
		var color: Color = BuildingCatalog.COLORS[layout.kind_of(slot)]
		if _ruined.has(slot):
			color = color.lerp(RUIN_COLOR, 0.6)
		var linked: bool = network.is_linked(slot) and not _unpaid.has(slot)
		var outline: Color = Color(color, BLUEPRINT_ALPHA if linked else BLUEPRINT_ALPHA * 0.5)
		var half: float = BuildingLayout.BODY * 0.5
		draw_rect(Rect2(at - Vector2(half, half), Vector2(BuildingLayout.BODY, BuildingLayout.BODY)), outline, false, 0.25)
		_draw_bar(at, float(layout.progress_of(slot)) / maxf(layout.cost_of(slot), 1.0), color)
	# Ammo bar under each turret running low.
	for slot: int in _ammo:
		var share: float = _ammo[slot] / maxf(magazine_of(layout.kind_of(slot)), 1.0)
		if share < ammo_bar_below:
			_draw_bar(layout.position_of(slot), share, AMMO_COLOR)
	# Store bar under each transmitter holding something (ore if any, else rubble).
	for slot: int in _store:
		var held: Vector2 = _store[slot]
		var holds_ore: bool = held.y >= 1.0
		if holds_ore or held.x >= 1.0:
			var share: float = (held.y if holds_ore else held.x) / store_size()
			_draw_bar(layout.position_of(slot), share, ORE_COLOR if holds_ore else RUBBLE_COLOR)
	# HP bar (second row) under each badly damaged building.
	for slot: int in _wear:
		var share: float = hp_of(slot) / BuildingCatalog.HP[layout.kind_of(slot)]
		if share < hp_bar_below:
			_draw_bar(layout.position_of(slot), share, HP_LOW_COLOR.lerp(HP_FULL_COLOR, share), 1)
	# Level dots along the top edge of each turret and transmitter that has levelled up.
	for slot: int in _xp:
		var level: int = level_of(slot)
		var corner: Vector2 = layout.position_of(slot) - Vector2(BuildingLayout.BODY, BuildingLayout.BODY) * 0.5
		for i: int in level:
			draw_rect(Rect2(corner + Vector2(0.15 + i * 1.0, 0.15), Vector2(0.7, 0.7)), Color(0.0, 0.0, 0.0, 0.7))
			draw_rect(Rect2(corner + Vector2(0.3 + i * 1.0, 0.3), Vector2(0.4, 0.4)), LEVEL_COLOR)
	var cargo_colors: Array[Color] = [POWER_COLOR, AMMO_COLOR, RUBBLE_COLOR, ORE_COLOR, REPAIR_COLOR]
	for packet: Packet in _packets:
		var color: Color = cargo_colors[packet.cargo]
		draw_rect(Rect2(packet.position() - Vector2(0.4, 0.4), Vector2(0.8, 0.8)), color)


static func _default_load_colors() -> Gradient:
	var colors: Gradient = Gradient.new()
	colors.offsets = PackedFloat32Array([0.0, 0.2, 0.5, 0.9, 1.0])
	colors.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0), Color(0.35, 1.0, 0.45), Color(1.0, 0.9, 0.25),
		Color(1.0, 0.25, 0.15), Color(0.55, 0.0, 0.05),
	])
	return colors


# A small bar under a building; [param row] 1 sits below row 0.
func _draw_bar(at: Vector2, share: float, color: Color, row: int = 0) -> void:
	var half: float = BuildingLayout.BODY * 0.5
	var corner: Vector2 = at + Vector2(-half, half + 0.3 + 0.6 * row)
	draw_rect(Rect2(corner, Vector2(BuildingLayout.BODY, 0.4)), Color(0.0, 0.0, 0.0, 0.6))
	draw_rect(Rect2(corner, Vector2(BuildingLayout.BODY * clampf(share, 0.0, 1.0), 0.4)), color)
