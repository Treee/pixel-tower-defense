class_name Buildings
extends Node2D
## All of the player's buildings and the power grid between them (DESIGN.md "Power grid",
## 2026-12-23). Placing a building costs rubble (buy; a generator's price rises with each one
## owned); the blueprint is then built with build power. Everything works
## anywhere (user, 2026-12-28: build anywhere in sight, transmitters are remote build power):
## - the core and built generators with power make build power (free) into one pool at the core
##   (RunState, ResourceCatalog.POWER, capped); [member overdrive] doubles that and every build
##   and refill rate, and then each point costs rubble;
## - every building that isn't dark (EMP) draws from the pool directly, wherever it stands. When the pool can't cover everything it serves ammo first,
##   then repair, then construction;
## - turret magazines are a build power buffer: a turret refills from the pool at
##   [member refill_rate], and its shots draw on what it holds;
## - every site builds and repairs itself at [member site_build_rate]; the core and each
##   transmitter in reach add their build rate ([member core_build_rate],
##   [member transmitter_build_rate], raised by transmitter levels), split evenly over the work
##   in their reach: repairs, then transmitter blueprints, then the rest;
## - built transmitters pick up the rubble and ore lying within their link range (what kills
##   throw and turrets dig loose, on the GPU) into their stores; what they hold goes to
##   the core's stock at once (dark, they fill up and wait);
## - built extractors turn the gas of the vent they stand on into rubble, straight into the core's
##   stock ([member explosive_rubble_rate], [member poison_rubble_rate]);
## - ground enemies bite buildings in their way (on the GPU); a damaged building is repaired,
##   and a wrecked one becomes a ruin: a blueprint again that rebuilds by
##   itself once its placement rubble is paid again (turret XP is kept).
## Draws links (colored by the build power flowing out along them, with dots moving at that
## rate), blueprints and bars; built buildings themselves are drawn by the GPU world (see
## [signal building_built]).

## A building finished (or a built one moved): the GPU world should show and run it with
## [param ammo] shots loaded (a transmitter: rubble, plus [param ore]), with its XP and
## [param wear] (damage taken).
signal building_built(slot: int, at: Vector2, kind: int, ammo: float, ore: float, xp: float, wear: float)
## A building was sold or a built one is gone: the GPU world should drop it.
signal building_removed(slot: int)
## The turret in [param slot] refilled [param shots] from the pool. Also sent with negative
## amounts when a transmitter's stores go to the core (rubble, and [param ore]).
signal ammo_delivered(slot: int, shots: float, ore: float)
## [param power] build power left the pool as ammo for a turret of [param kind] (tuning readout).
signal ammo_sent(kind: int, power: int)
## [param hp] of wear was repaired on [param slot]: the GPU world should take it off.
signal repaired(slot: int, hp: float)
## [param power] build power left the pool to repair buildings (tuning readout).
signal repair_sent(power: int)
## Enemies wrecked the building in [param slot]: it is a ruin (a blueprint) now.
signal building_ruined(slot: int)
## A refinery's aura gave the turret in [param slot] [param shots] element charges (the GPU
## world adds them).
signal element_delivered(slot: int, shots: float)
## The turret in [param slot] came into a refinery's aura: its shots carry [param element]
## (an ElementCatalog id) while its charges last.
signal element_changed(slot: int, element: int)


@export_group("Power")
## Build power per second the core makes (3 until 2026-12-15, user: 10).
@export var core_power_rate: float = 10.0
## Build power per second each built generator with power makes.
@export var generator_power_rate: float = 2.0
## Overdrive: build power output, build rates and refill rates are multiplied by this...
@export var overdrive_boost: float = 2.0
## ...and each point of build power costs this much rubble while it is on (build power is
## otherwise free; 2026-12-13).
@export var overdrive_rubble_per_power: int = 1

@export_group("Extractors")
## Rubble per second an extractor makes on a vent of explosive gas (more than poison: losing it is
## riskier; first numbers, 2026-12-28).
@export var explosive_rubble_rate: float = 2.0
## Rubble per second an extractor makes on a vent of poison gas.
@export var poison_rubble_rate: float = 1.0

@export_group("Build and refill")
## Build power per second every blueprint and damaged building puts into itself, wherever it
## stands, so nothing needs a transmitter to get built (user, 2026-12-28).
@export var site_build_rate: float = 5.0
## Build power per second the core adds to the repairs and blueprints in its reach.
@export var core_build_rate: float = 10.0
## Build power per second each transmitter adds to the repairs and blueprints in its reach (as
## much as the core; user, 2026-12-28: building far out was too slow at 2).
@export var transmitter_build_rate: float = 10.0
## Build rate a transmitter gains per level, as a share of its base (RelayLevels).
@export var transmitter_level_bonus: float = 0.2
## Build power per second one turret's magazine (a refinery's tank) can take from the pool.
@export var refill_rate: float = 2.0
## Seconds between supply steps (refill, repair, construction, shipping stores): the grid
## doesn't need every frame, and each step hands out what the time since the last one allows.
@export_range(0.02, 0.5, 0.01) var supply_interval: float = 0.1
## Milliseconds per frame the problem sweep may take (see problems()): it checks buildings a
## slice at a time, so with 100k buildings a full pass takes a few seconds instead of one frame
## of a second or more (scale bench, 2026-12-23).
@export_range(0.1, 4.0, 0.1) var problem_sweep_ms: float = 1.0
## Element charges a turret in a refinery's aura keeps on hand, in build power's worth of
## its shots; it is topped up once it falls below half of that.
@export var element_reserve_power: float = 2.0
## HP of wear one build power repairs.
@export var repair_per_power: float = 5.0

@export_group("Grid")
## Network link range in world pixels (relays to relays, relays to buildings, and how far a
## relay builds and repairs). 28 since 2026-12-23 (user: a little more range; was 24).
@export var link_range: float = 28.0
## Minimum distance between building centers, in world pixels.
@export var spacing: float = 6.0

@export_group("Look")
## Link color by flow (build power per second over [member flow_full], 0 to 1): white idle,
## green, yellow, red, deep red at full. Built in code when left empty.
@export var link_load_colors: Gradient
## Build power per second through a link that draws it in the gradient's last color.
@export var flow_full: float = 10.0
## Seconds over which a link's shown flow follows the real one (so dots don't jump).
@export var flow_smoothing: float = 1.0
## How fast the flow dots move along links, in world pixels per second.
@export var flow_dot_speed: float = 30.0
## Dots per build power flowing (1: one dot passes for every point of build power).
@export var flow_dots_per_power: float = 1.0
## Glow around busy links: halo opacity at full flow (idle links don't glow).
@export_range(0.0, 1.0, 0.05) var link_glow: float = 0.35
## Widest halo, in world pixels, at full flow.
@export_range(0.5, 6.0, 0.25) var link_glow_width: float = 3.0
## The HP bar shows only below this share of full HP (a building above it draws none).
@export_range(0.0, 1.0, 0.05) var hp_bar_below: float = 0.95
## The ammo bar shows only below this share of a full magazine, so firing turrets stay quiet.
@export_range(0.0, 1.0, 0.05) var ammo_bar_below: float = 0.5
## Zoom (screen pixels per world pixel) from which bars, level dots and flow dots are drawn:
## below it they are under a pixel and skipped, so a zoomed-out view of a huge base doesn't
## walk every building each frame (scale bench, 2026-12-23).
@export_range(1.0, 8.0, 0.5) var detail_min_zoom: float = 3.0

## Milliseconds per frame spent taking in the GPU's levels (see set_ammo_levels): ammo, stores,
## XP and wear are copied a slice of the buildings at a time, so with 100k buildings a full pass
## takes about a second instead of a tenth of a second in one frame (scale bench, 2026-12-28). A
## small base is taken in whole at once.
@export_range(0.1, 4.0, 0.1) var level_sweep_ms: float = 1.0

const POWER_COLOR: Color = Color(1.0, 0.85, 0.4)
const AMMO_COLOR: Color = Color(1.0, 0.45, 0.35)
const RUBBLE_COLOR: Color = Color(0.8, 0.6, 0.4)
const ORE_COLOR: Color = Color(0.95, 0.55, 0.3)
const LEVEL_COLOR: Color = Color(1.0, 1.0, 0.85)
const RUIN_COLOR: Color = Color(1.0, 0.3, 0.2)
## HP bar colors: healthy, then wrecked.
const HP_FULL_COLOR: Color = Color(0.4, 1.0, 0.45)
const HP_LOW_COLOR: Color = Color(1.0, 0.25, 0.15)
const BLUEPRINT_ALPHA: float = 0.45

## The work relays put build rate into, in the order they serve it: repairs, then transmitter
## blueprints (the grid grows before what will hang off it; user, 2026-12-16), then the rest.
enum Work { REPAIR, RELAY_BUILD, BUILD }
## Trouble worth a marker over the building and an alert (see [method problems]), most urgent
## first. Normal construction and routine damage are not trouble.
enum Problem { RUIN, DARK, NO_AMMO, STORE_FULL }
const PROBLEM_NAMES: Array[String] = ["Ruin waiting for rubble", "Dark (EMP)", "Out of ammo", "Store full"]
## A turret counts as out of ammo once it has been empty this long.
const AMMO_ALERT_SECONDS: float = 3.0

var layout: BuildingLayout = BuildingLayout.new()
var network: Network = Network.new()
## The core's overdrive switch (see [member overdrive_boost]).
var overdrive: bool = false

var _run_state: RunState
var _clock: float = 0.0
# Blueprint slot -> when it was placed (ruins: when they fell).
var _build_since: Dictionary[int, float] = {}
# Blueprint slot -> build power put in that hasn't made a whole point of progress yet.
var _build_carry: Dictionary[int, float] = {}
# Turret (and refinery) slot -> shots it holds, as last read from the GPU plus refills since.
var _ammo: Dictionary[int, float] = {}
# Turret slot -> since when it has been empty.
var _ammo_since: Dictionary[int, float] = {}
# Element charges by slot, as last read from the GPU plus charges sent since.
var _element_shots: PackedFloat32Array = PackedFloat32Array()
# Built refineries.
var _refineries: Dictionary[int, bool] = {}
# Built extractors, and the fraction of a rubble they made so far.
var _extractors: Dictionary[int, bool] = {}
var _extract_charge: float = 0.0
# Says which gas an extractor stands on (see set_masks).
var _masks: WorldMasks = null
# The slots with something to do, so the supply step visits only those and not every building:
# turrets and refineries with room for a shot, transmitters holding a whole unit, and buildings
# with wear worth repairing. Filled as the levels come in (_take_level).
var _hungry: Dictionary[int, bool] = {}
var _stocked: Dictionary[int, bool] = {}
var _worn: Dictionary[int, bool] = {}
# The GPU's last levels by slot (see set_ammo_levels), kept current with what was sent since, and
# the sweep that copies them into the records above: the next slot and how many are left.
var _levels: PackedVector4Array = PackedVector4Array()
var _level_next: int = 0
var _levels_left: int = 0
# Turret slot -> the element a refinery's aura gave it (sent once per change).
var _aura_element: Dictionary[int, int] = {}
# Refinery slot -> the element the player set on it (absent = BuildingCatalog.REFINERY_ELEMENT).
# Kept through moves and ruins, dropped on sale.
var _refinery_element: Dictionary[int, int] = {}
# Transmitter slot -> (rubble, ore) in its stores, as last read from the GPU minus shipments since.
var _store: Dictionary[int, Vector2] = {}
## Turrets' XP (damage dealt, read from the GPU; see TurretLevels) and transmitters' XP (build
## power they put in; see RelayLevels).
var _xp: Dictionary[int, float] = {}
# Built building slot -> damage taken (as last read from the GPU, minus repairs since).
var _wear: Dictionary[int, float] = {}
# Ruins (wrecked buildings waiting to be rebuilt), and those whose rubble isn't paid yet.
var _ruined: Dictionary[int, bool] = {}
var _unpaid: Dictionary[int, bool] = {}
# Game clock time until which each building is dark after an electric enemy's EMP (GPU
# readback): no firing or gathering (GPU), no relaying, building or refilling (here).
var _dark_until: Dictionary[int, float] = {}
# Fractional build power made so far.
var _production_charge: float = 0.0
# Seconds since the last supply step.
var _supply_elapsed: float = 0.0
# Build power drawn but not yet taken off the pool (it is taken in whole points): ammo per
# turret kind, repair, construction.
var _owed_ammo: Dictionary[int, float] = {}
var _owed_repair: float = 0.0
var _owed_build: float = 0.0
var _grid_version: int = -1
# Building slot -> the relays in its reach, as of _grid_version (network.version).
var _reach: Dictionary[int, Array] = {}
# Building slot -> its Problem, for the buildings in trouble as the sweep last saw them.
var _problem: Dictionary[int, int] = {}
# The slot the problem sweep looks at next.
var _sweep_next: int = 0
# Line (relay, the building it feeds) -> build power per second going along it, smoothed.
var _flow: Dictionary[Vector4, float] = {}
# The links ready to draw, rebuilt from _flow each supply step (not each frame): line ends in
# pairs, one color per line, the halos in strength bins (HALO_BINS per layer), and for the flow
# dots each link's rate, with the links bucketed by the cell of their start (DOT_CELL px).
var _link_points: PackedVector2Array = PackedVector2Array()
var _link_colors: PackedColorArray = PackedColorArray()
var _link_rates: PackedFloat32Array = PackedFloat32Array()
var _halo_points: Array[PackedVector2Array] = []
var _halo_colors: Array[PackedColorArray] = []
var _link_cells: Dictionary[Vector2i, Array] = {}
const HALO_BINS: int = 4
const DOT_CELL: float = 64.0
# Build power per second the last supply step put into ammo, and into repair and construction.
var _ammo_rate: float = 0.0
var _work_rate: float = 0.0
# Repairs and blueprints the last supply step found to work on.
var _job_count: int = 0
# True once the core has fallen: nothing is made, refilled, built or shipped any more.
var _shut_down: bool = false
# Upgrade multipliers (see apply_upgrade).
var _generator_scale: float = 1.0
var _core_scale: float = 1.0
var _core_build_scale: float = 1.0
var _transmitter_build_scale: float = 1.0
var _refill_scale: float = 1.0
var _store_scale: float = 1.0
var _ammo_scale: float = 1.0
var _magazine_scale: float = 1.0
var _generator_rise: float = UpgradeCatalog.BASE_GENERATOR_RISE
## What the tech tree multiplies build power and extractor income by (Economy track).
var income_scale: float = 1.0
## The tech tree's Damage level: part of combat_scales.
var tech_damage_level: int = 0
# Turret kind -> this run's combat upgrade multipliers (damage, fire rate, range).
var _combat_scales: Dictionary[int, Vector3] = {}
# Rubble paid for each building's placement (refunded when sold).
var _paid: Dictionary[int, int] = {}


## Keeps the layout's spacing mask for a [param world_size] map (see BuildingLayout.enable_mask).
func set_world_size(world_size: int) -> void:
	layout.enable_mask(world_size)


## Hands down the world masks (main keeps them current): they say which vent an extractor stands on.
func set_masks(masks: WorldMasks) -> void:
	_masks = masks


## Hands down what the buildings need: the run's wallet and where the core is.
func setup(run_state: RunState, core_at: Vector2, core_radius: float, max_buildings: int = 0) -> void:
	_run_state = run_state
	layout = BuildingLayout.new(core_at, core_radius + BuildingLayout.BODY * 0.5 + 1.0)
	layout.spacing = spacing
	layout.max_slots = max_buildings
	network = Network.new(core_at, link_range)
	if link_load_colors == null:
		link_load_colors = _default_load_colors()


## Applies an upgrade track (an UpgradeCatalog id) at [param level]; tracks that aren't about
## buildings or the grid are ignored.
func apply_upgrade(track: int, level: int) -> void:
	var value: float = UpgradeCatalog.scale(track, level)
	match track:
		UpgradeCatalog.TRANSMITTER_BUILD_RATE:
			_transmitter_build_scale = value
		UpgradeCatalog.REFILL_RATE:
			_refill_scale = value
		UpgradeCatalog.GENERATOR_OUTPUT:
			_generator_scale = value
		UpgradeCatalog.CORE_BUILD_RATE:
			_core_build_scale = value
		UpgradeCatalog.CORE_OUTPUT:
			_core_scale = value
		UpgradeCatalog.STORE_SIZE:
			_store_scale = value
		UpgradeCatalog.AMMO_EFFICIENCY:
			_ammo_scale = value
		UpgradeCatalog.MAGAZINE_SIZE:
			_magazine_scale = value
			for slot: int in _ammo:
				_note_ammo(slot) # Full magazines have room again.
		UpgradeCatalog.GENERATOR_DESIGN:
			_generator_rise = UpgradeCatalog.generator_rise(level)
		UpgradeCatalog.LINK_RANGE:
			network.link_range = link_range * value
			_rebuild_network()
	var kind: int = UpgradeCatalog.kind_of(track)
	if kind >= 0 and not UpgradeCatalog.is_unlock(track):
		var scales: Vector3 = _combat_scales.get(kind, Vector3.ONE)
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
	var owned: int = extra + layout.count_of(kind)
	return roundi(base * pow(1.0 + _generator_rise, owned))


## Pays the placement cost in rubble and places the blueprint; returns its slot, or
## BuildingLayout.NO_BUILDING when the rubble isn't there.
func buy(at: Vector2, kind: int) -> int:
	if layout.is_full():
		return BuildingLayout.NO_BUILDING
	var cost: int = placement_cost(kind)
	if not _run_state.spend(cost, ResourceCatalog.RUBBLE, "Buildings"):
		return BuildingLayout.NO_BUILDING
	var slot: int = place(at, kind)
	_paid[slot] = cost
	return slot


## Places a blueprint of [param kind] without charging for it (buy charges); it is built once
## its cost in build power has been put in.
func place(at: Vector2, kind: int) -> int:
	var slot: int = layout.add(at, kind, BuildingCatalog.COSTS[kind])
	if slot == BuildingLayout.NO_BUILDING:
		return slot # Every slot is taken (BuildingLayout.max_slots).
	_build_since[slot] = _clock
	var cost_start: int = Time.get_ticks_usec()
	_refresh_grid()
	network.add_building(layout, slot)
	if network.is_relay(slot):
		_forget_reach_near(at) # Placed built (no cost): it relays at once.
	_grid_version = network.version # A blueprint is only a planned relay: no reach changed.
	FrameCosts.add(&"network", cost_start)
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


## Removes [param slot] and returns its refund in rubble (see refund_of); the build power put
## into it is lost.
func sell(slot: int) -> int:
	if not layout.has(slot):
		return 0
	var refund: int = refund_of(slot)
	if layout.is_built(slot):
		building_removed.emit(slot)
	var cost_start: int = Time.get_ticks_usec()
	var at: Vector2 = layout.position_of(slot)
	var relay: bool = network.is_relay(slot)
	_refresh_grid()
	network.remove_building(slot)
	layout.remove(slot)
	if relay:
		_forget_reach_near(at) # Only what it reached loses a relay.
	_grid_version = network.version
	FrameCosts.add(&"network", cost_start)
	for record: Dictionary in [_build_since, _build_carry, _ammo, _ammo_since, _store, _xp, _paid, _wear,
			_ruined, _unpaid, _aura_element, _refinery_element, _reach, _problem, _refineries, _extractors, _hungry, _stocked, _worn]:
		record.erase(slot)
	_set_element_shots(slot, 0.0)
	return refund


func toggle_overdrive() -> void:
	overdrive = not overdrive


## Build power per second the core and generators with power make now (overdrive included).
func power_rate() -> float:
	return (core_power_rate * _core_scale + generator_count() * generator_power_rate * _generator_scale) \
		* income_scale * _boost()


## Rubble burned per point of build power now: none, unless overdrive is on.
func rubble_cost_per_power() -> int:
	return overdrive_rubble_per_power if overdrive else 0


## Build power per second [param relay] (Network.CORE or a transmitter) can put into the work
## in its reach now: the core's or a transmitter's rate, its level and overdrive included. Not
## asking whether it is dark (see has_power).
func build_rate_of(relay: int) -> float:
	if relay == Network.CORE:
		return core_build_rate * _core_build_scale * _boost()
	if not layout.has(relay) or layout.kind_of(relay) != BuildingCatalog.TRANSMITTER:
		return 0.0
	return transmitter_build_rate * _transmitter_build_scale \
			* RelayLevels.build_scale(level_of(relay), transmitter_level_bonus) * _boost()


## Build power per second a site puts into itself, with no relay in reach (overdrive included).
func site_rate() -> float:
	return site_build_rate * _boost()


## The most build power per second a lone job at [param at] would get now: its own site_rate and
## every working relay in reach.
func build_rate_at(at: Vector2) -> float:
	var total: float = site_rate()
	for relay: int in network.relays_in_reach(at):
		if _relay_powered(relay):
			total += build_rate_of(relay)
	return total


## The most build power per second the base can put to work now: build_rate_of every working
## relay, and the site_rate of each job there is.
func build_rate() -> float:
	var total: float = site_rate() * _job_count
	for relay: int in network.relays():
		if _relay_powered(relay):
			total += build_rate_of(relay)
	return total


## Build power per second one turret can refill now (overdrive included).
func turret_refill_rate() -> float:
	return refill_rate * _refill_scale * _boost()


## Share of the whole grid's build rate the last supply step put to work (repair and
## construction), 0 to 1.
func build_busy() -> float:
	var rate: float = build_rate()
	return clampf(_work_rate / rate, 0.0, 1.0) if rate > 0.0 else 0.0


## The core has fallen: no more build power, ammo, repairs or shipping.
func shut_down() -> void:
	_shut_down = true
	_flow.clear()
	_cache_links()
	queue_redraw()


## Build power still missing across every blueprint (ruins included).
func backlog() -> int:
	var total: int = 0
	for slot: int in _build_since:
		total += layout.remaining(slot)
	return total


## Turrets that have been empty for at least [param seconds]: dark, or the pool ran dry.
func ammo_waiting(seconds: float) -> int:
	var count: int = 0
	for slot: int in _ammo_since:
		if _clock - _ammo_since[slot] >= seconds:
			count += 1
	return count


## Blueprints (and paid ruins) waiting for build power.
func build_waiting() -> int:
	return _build_since.size() - _unpaid.size()


## The paid blueprint (or ruin) that has waited longest for build power, if it has waited at
## least [param seconds]; BuildingLayout.NO_BUILDING when none has. The bot puts a transmitter
## by it when the pool has power but the build rate there falls short.
func longest_waiting(seconds: float) -> int:
	var oldest: int = BuildingLayout.NO_BUILDING
	var since: float = _clock - seconds
	for slot: int in _build_since:
		if not _unpaid.has(slot) and _build_since[slot] <= since:
			oldest = slot
			since = _build_since[slot]
	return oldest


## Built generators that aren't dark.
func generator_count() -> int:
	var count: int = layout.built_count_of(BuildingCatalog.GENERATOR)
	for slot: int in _dark_until:
		if is_dark(slot) and layout.is_built(slot) and layout.kind_of(slot) == BuildingCatalog.GENERATOR:
			count -= 1
	return count


## The gas (VentSpot.Gas) under the extractor in [param slot], or VentSpot.NONE.
func vent_gas_of(slot: int) -> int:
	if _masks == null or not layout.has(slot) or layout.kind_of(slot) != BuildingCatalog.EXTRACTOR:
		return VentSpot.NONE
	return _masks.vent_gas(layout.position_of(slot))


## Rubble per second an extractor makes from [param gas] (VentSpot.Gas; nothing from NONE).
func gas_rubble_rate(gas: int) -> float:
	match gas:
		VentSpot.Gas.EXPLOSIVE:
			return explosive_rubble_rate * income_scale
		VentSpot.Gas.POISON:
			return poison_rubble_rate * income_scale
	return 0.0


## Rubble per second the extractor in [param slot] makes now (nothing while it is dark or not built).
func extract_rate_of(slot: int) -> float:
	return gas_rubble_rate(vent_gas_of(slot)) if _extractors.has(slot) and has_power(slot) else 0.0


## Rubble per second all extractors make now.
func extract_rate() -> float:
	var total: float = 0.0
	for slot: int in _extractors:
		total += extract_rate_of(slot)
	return total


## Whether [param slot] gets build power now: anything that isn't dark does, wherever it stands
## (user, 2026-12-28).
func has_power(slot: int) -> bool:
	return not is_dark(slot)


## The grid's measured state for the statistics window: built buildings per kind, blueprints,
## build power made per second, the grid's build rate and how much of it worked, the build power
## per second going into ammo, what is waiting ([repairs, empty turrets, blueprints]), the build
## power still missing and the [param limit] links with the most flowing out along them
## ({from, to (names), rate (build power per second)}), busiest first.
func network_stats(limit: int = 8) -> Dictionary:
	var built: Dictionary[int, int] = {}
	var blueprints: int = layout.count()
	for kind: int in BuildingCatalog.NAMES.size():
		var standing: int = layout.built_count_of(kind)
		if standing > 0:
			built[kind] = standing
			blueprints -= standing
	var repairs: int = _worn.size()
	var links: Array[Dictionary] = []
	for key: Vector4 in _flow:
		links.append({"from": _point_name(Vector2(key.x, key.y)), "to": _point_name(Vector2(key.z, key.w)),
			"rate": _flow[key]})
	links.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["rate"] > b["rate"])
	if links.size() > limit:
		links.resize(limit)
	return {"built": built, "blueprints": blueprints, "power_rate": power_rate(), "build_rate": build_rate(),
		"build_used": _work_rate, "ammo_rate": _ammo_rate, "waiting": [repairs, ammo_waiting(0.0), build_waiting()],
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
## problem}] with problem a [enum Problem], lowest slot first. For the exception markers and
## alerts. The problems come from a sweep that checks buildings a slice at a time
## (problem_sweep_ms a frame, and once more here), so with many buildings a change shows up
## within a pass, not at once; a small base is checked whole on every call.
func problems() -> Array[Dictionary]:
	_sweep_problems(roundi(problem_sweep_ms * 1000.0))
	var slots: Array[int] = []
	slots.assign(_problem.keys())
	slots.sort()
	var result: Array[Dictionary] = []
	for slot: int in slots:
		result.append({"slot": slot, "kind": layout.kind_of(slot), "at": layout.position_of(slot),
			"problem": _problem[slot]})
	return result


# Checks buildings for problems from where the last sweep stopped, until every slot was seen
# once or [param budget_usec] is used up; keeps what it finds in _problem.
func _sweep_problems(budget_usec: int) -> void:
	var end: int = layout.slot_end()
	var start: int = Time.get_ticks_usec()
	for visited: int in end:
		if _sweep_next >= end:
			_sweep_next = 0
		var slot: int = _sweep_next
		_sweep_next += 1
		if layout.has(slot):
			var problem: int = problem_of(slot)
			if problem >= 0:
				_problem[slot] = problem
			else:
				_problem.erase(slot)
		if visited % 64 == 63 and Time.get_ticks_usec() - start >= budget_usec:
			return


## [param slot]'s most urgent [enum Problem], or -1.
func problem_of(slot: int) -> int:
	if _unpaid.has(slot):
		return Problem.RUIN
	if is_dark(slot):
		return Problem.DARK
	if not layout.is_built(slot):
		return -1
	var kind: int = layout.kind_of(slot)
	if BuildingCatalog.uses_ammo(kind) and _clock - _ammo_since.get(slot, _clock) >= AMMO_ALERT_SECONDS:
		return Problem.NO_AMMO
	if BuildingCatalog.has_store(kind):
		var held: Vector2 = _store.get(slot, Vector2.ZERO)
		if maxf(held.x, held.y) >= store_size():
			return Problem.STORE_FULL
	return -1


## A snapshot of [param slot] (or Network.CORE) for the UI, or null when there is no such
## building (sold). See BuildingInfo.
func info(slot: int) -> BuildingInfo:
	if slot == Network.CORE:
		return _core_info()
	if not layout.has(slot):
		return null
	var kind: int = layout.kind_of(slot)
	var result: BuildingInfo = BuildingInfo.new()
	result.slot = slot
	result.kind = kind
	result.title = "%s #%d" % [BuildingCatalog.NAMES[kind], slot]
	result.description = BuildingCatalog.DESCRIPTIONS[kind]
	result.max_hp = BuildingCatalog.HP[kind]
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
		result.xp_unit = "build power put in"
		result.xp = _xp.get(slot, 0.0)
		result.level = RelayLevels.level_of(result.xp)
		result.max_level = RelayLevels.MAX_LEVEL
		result.next_xp = RelayLevels.xp_for(result.level + 1) if result.level < result.max_level else 0.0
		if result.level > 0:
			result.level_bonus = "build rate +%d%%" % roundi(
				(RelayLevels.build_scale(result.level, transmitter_level_bonus) - 1.0) * 100.0)
	elif kind == BuildingCatalog.GENERATOR:
		result.has_output = true
		result.power_rate = generator_power_rate * _generator_scale * income_scale * _boost() \
			if result.is_built() and has_power(slot) else 0.0
	elif kind == BuildingCatalog.EXTRACTOR:
		result.has_extraction = true
		result.rubble_rate = extract_rate_of(slot)
		result.vent_gas = vent_gas_of(slot)
	if network.is_relay(slot):
		_relay_info(slot, result)
	return result


## Snapshots of several buildings at once; sold slots are left out.
func infos(slots: Array[int]) -> Array[BuildingInfo]:
	var result: Array[BuildingInfo] = []
	for slot: int in slots:
		var one: BuildingInfo = info(slot)
		if one != null:
			result.append(one)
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
	for slot: int in layout.slot_end():
		if layout.is_built(slot):
			total += turret_dps(slot)
	return total


## A turret kind's combat multipliers: (damage, fire rate, range), from this run's upgrades and
## the tech tree. Main hands them on to the GPU.
func combat_scales(kind: int) -> Vector3:
	var scales: Vector3 = _combat_scales.get(kind, Vector3.ONE)
	scales.x *= TechCatalog.turret_damage(kind, tech_damage_level)
	return scales


func _core_info() -> BuildingInfo:
	var result: BuildingInfo = BuildingInfo.new()
	result.slot = Network.CORE
	result.is_core = true
	result.title = "Core"
	result.description = "The heart of the base: makes build power for every building and speeds up building and repair in its reach"
	result.has_output = true
	result.power_rate = power_rate()
	result.has_overdrive = true
	result.overdrive = overdrive
	result.overdrive_note = "x%s output, build and refill rates, %d rubble per build power" % [_num(overdrive_boost),
		overdrive_rubble_per_power]
	var stats: Dictionary = network_stats(0)
	result.waiting_counts = PackedInt32Array(stats["waiting"])
	_relay_info(Network.CORE, result)
	return result


# A relay's build rate and the work in its reach.
func _relay_info(relay: int, result: BuildingInfo) -> void:
	result.is_relay = true
	result.build_rate = build_rate_of(relay) if relay == Network.CORE or has_power(relay) else 0.0
	for slot: int in _build_since:
		if not _unpaid.has(slot) and _reach_of(slot).has(relay):
			result.work_count += 1
	for slot: int in _worn:
		if _reach_of(slot).has(relay):
			result.work_count += 1


static func _num(value: float) -> String:
	return String.num(value, 1).trim_suffix(".0")


## Takes the turrets' ammo, the transmitters' stores and every building's wear as read from the
## GPU (see [signal GpuWorld.ammo_read]); buildings worn down to nothing become ruins. They are
## copied in a slice at a time (level_sweep_ms now and each frame): a small base at once.
func set_ammo_levels(levels: PackedVector4Array) -> void:
	_levels = levels
	_levels_left = levels.size()
	_sweep_levels(roundi(level_sweep_ms * 1000.0))


# Takes in the last levels from where the sweep stopped, until every slot was seen once or
# [param budget_usec] is used up. New levels arriving midway just start the count again: the
# sweep goes on from its slot, so every slot gets its turn.
func _sweep_levels(budget_usec: int) -> void:
	var start: int = Time.get_ticks_usec()
	var visited: int = 0
	while _levels_left > 0:
		if _level_next >= _levels.size():
			_level_next = 0
		_levels_left -= 1
		_level_next += 1
		_take_level(_level_next - 1)
		visited += 1
		if visited % 64 == 0 and Time.get_ticks_usec() - start >= budget_usec:
			return


# Copies [param slot]'s last levels into its records and notes what it needs.
func _take_level(slot: int) -> void:
	if not _wear.has(slot):
		return # Empty, or not built.
	var level: Vector4 = _levels[slot]
	if _ammo.has(slot):
		_ammo[slot] = level.x
		_xp[slot] = level.z
		_note_ammo(slot)
	elif _store.has(slot):
		_store[slot] = Vector2(level.x, level.y)
		if level.x >= 1.0 or level.y >= 1.0:
			_stocked[slot] = true
	_wear[slot] = maxf(level.w, 0.0)
	_note_wear(slot)
	if _wear[slot] >= BuildingCatalog.HP[layout.kind_of(slot)]:
		ruin(slot)


# Notes whether [param slot] has room for a shot (_hungry) and since when it has been empty.
func _note_ammo(slot: int) -> void:
	var held: float = _ammo[slot]
	if magazine_of(layout.kind_of(slot)) - held >= 1.0:
		_hungry[slot] = true
	else:
		_hungry.erase(slot)
	if held >= 1.0:
		_ammo_since.erase(slot)
	elif not _ammo_since.has(slot):
		_ammo_since[slot] = _clock


# Notes whether [param slot] has wear worth repairing.
func _note_wear(slot: int) -> void:
	if _wear[slot] >= 1.0:
		_worn[slot] = true
	else:
		_worn.erase(slot)


# Changes [param slot]'s last levels by [param change], which was just sent to the GPU, so a
# sweep that gets to the slot later doesn't undo it.
func _adjust_level(slot: int, change: Vector4) -> void:
	if slot < _levels.size():
		_levels[slot] += change


func _set_element_shots(slot: int, shots: float) -> void:
	if slot >= _element_shots.size():
		if shots == 0.0:
			return
		_element_shots.resize(slot + 1)
	_element_shots[slot] = shots


## Takes each slot's element charges as read from the GPU (see
## [signal GpuWorld.element_shots_read]), then lets the refineries' auras top turrets up.
func set_element_shots(shots: PackedFloat32Array) -> void:
	_element_shots = shots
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
## BuildingCatalog.REFINERY_AURA of a working refinery (built, with power, not dark) fires the
## element of the nearest one (each refinery's own, see element_of); below half its reserve
## (element_reserve_power) it gets charges from the nearest such refinery of that element with
## fuel, which pays one fuel (one build power) per build power's worth of the turret's shots. A
## turret out of every aura keeps what charges it has; then it fires plain.
func _feed_auras() -> void:
	var refineries: Array[int] = []
	for slot: int in _refineries:
		if has_power(slot):
			refineries.append(slot)
	if refineries.is_empty():
		return
	var reach: float = BuildingCatalog.REFINERY_AURA
	var reach_sq: float = reach * reach
	var near: Dictionary[int, bool] = {} # Every building round a refinery, once.
	for refinery: int in refineries:
		var corner: Vector2 = layout.position_of(refinery) - Vector2(reach, reach)
		for slot: int in layout.slots_in_rect(Rect2(corner, Vector2(reach, reach) * 2.0).grow(1.0)):
			near[slot] = true
	for slot: int in near:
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
		var held: float = element_shots_of(slot)
		if held >= reserve * 0.5:
			continue
		var fuel: float = minf((reserve - held) / per_power, _ammo[source])
		_ammo[source] -= fuel
		_adjust_level(source, Vector4(-fuel, 0.0, 0.0, 0.0))
		_note_ammo(source)
		ammo_delivered.emit(source, -fuel, 0.0)
		_set_element_shots(slot, held + fuel * per_power)
		element_delivered.emit(slot, fuel * per_power)


## The element charges the turret in [param slot] holds (as last read, plus charges sent since).
func element_shots_of(slot: int) -> float:
	return _element_shots[slot] if slot < _element_shots.size() else 0.0


## Takes the GPU's dark seconds per slot (an electric enemy's EMP), read with the ammo.
func set_dark(seconds: PackedFloat32Array) -> void:
	for slot: int in _dark_until.keys():
		if _dark_until[slot] <= _clock:
			_dark_until.erase(slot)
	if seconds.count(0.0) == seconds.size():
		return # Nothing is dark, as nearly always: no walk over every slot.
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
	for record: Dictionary in [_ammo, _ammo_since, _store, _wear, _dark_until, _aura_element, _build_carry,
			_refineries, _extractors, _hungry, _stocked, _worn]:
		record.erase(slot)
	_set_element_shots(slot, 0.0)
	_ruined[slot] = true
	_build_since[slot] = _clock
	if not _run_state.spend(_paid.get(slot, 0), ResourceCatalog.RUBBLE, "Rebuilding"):
		_unpaid[slot] = true
	if layout.kind_of(slot) == BuildingCatalog.TRANSMITTER:
		_relay_changed(slot, false) # A wrecked transmitter stops relaying (others change nothing there).
	building_ruined.emit(slot)


func _process(delta: float) -> void:
	if _shut_down:
		return
	# Timed in parts so a spike names the step (FrameCosts: buildings_produce, _supply).
	var cost_start: int = Time.get_ticks_usec()
	_clock += delta
	_pay_ruins()
	_produce(delta)
	_extract(delta)
	FrameCosts.add(&"buildings_produce", cost_start)
	cost_start = Time.get_ticks_usec()
	_sweep_levels(roundi(level_sweep_ms * 1000.0))
	FrameCosts.add(&"buildings_levels", cost_start)
	_supply_elapsed += delta
	if _supply_elapsed >= supply_interval:
		cost_start = Time.get_ticks_usec()
		_supply(_supply_elapsed)
		_supply_elapsed = 0.0
		FrameCosts.add(&"buildings_supply", cost_start)
	cost_start = Time.get_ticks_usec()
	_sweep_problems(roundi(problem_sweep_ms * 1000.0))
	FrameCosts.add(&"buildings_problems", cost_start)
	queue_redraw()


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


# The core and generators that aren't dark make build power into the pool until it is full.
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


# Extractors turn their vents' gas into rubble, whole units at a time.
func _extract(delta: float) -> void:
	if _extractors.is_empty():
		return
	_extract_charge += extract_rate() * delta
	var units: int = floori(_extract_charge)
	if units > 0:
		_extract_charge -= units
		_run_state.add(ResourceCatalog.RUBBLE, units, "Extractors")


# One supply step over the last [param dt] seconds: ammo, then repair, then construction, out of
# what the pool holds; then the transmitters' stores go home and the shown flow follows.
func _supply(dt: float) -> void:
	var budget: float = _run_state.amount_of(ResourceCatalog.POWER) - _owed_total()
	var flow: Dictionary[Vector4, float] = {}
	budget = _refill(dt, budget)
	_work(dt, budget, flow)
	_charge_pool()
	_ship_stores()
	_update_flow(flow, dt)


# Turrets that aren't dark refill their magazines from [param budget] (build power the pool can give),
# each at the refill rate; returns what is left. Visits only those with room (_hungry), and stops
# when the budget is gone.
func _refill(dt: float, budget: float) -> float:
	var most: float = turret_refill_rate() * dt
	var used: float = 0.0
	for slot: int in _hungry.keys(): # A copy: _note_ammo takes full ones out.
		if budget <= 0.0:
			break
		if not has_power(slot):
			continue
		var kind: int = layout.kind_of(slot)
		var per_power: float = shots_per_power(kind)
		var room: float = magazine_of(kind) - _ammo[slot]
		if room >= 1.0:
			var power: float = minf(minf(room / per_power, most), budget)
			budget -= power
			used += power
			_ammo[slot] += power * per_power
			_adjust_level(slot, Vector4(power * per_power, 0.0, 0.0, 0.0))
			ammo_delivered.emit(slot, power * per_power, 0.0)
			_owed_ammo[kind] = _owed_ammo.get(kind, 0.0) + power
		_note_ammo(slot)
	_ammo_rate = used / dt
	return budget


# [param dt] seconds of building and repairing out of [param budget], tier by tier: repairs, then
# transmitter blueprints, then the other blueprints. Each job first puts in its own site_rate;
# then every working relay splits its build rate evenly over the jobs in its reach (what a job
# doesn't need goes to the rest).
func _work(dt: float, budget: float, flow: Dictionary[Vector4, float]) -> void:
	var tiers: Array[Array] = [[], [], []]
	for slot: int in _worn:
		if has_power(slot):
			tiers[Work.REPAIR].append(slot)
	for slot: int in _build_since:
		if not _unpaid.has(slot) and has_power(slot):
			var relay_build: bool = layout.kind_of(slot) == BuildingCatalog.TRANSMITTER
			tiers[Work.RELAY_BUILD if relay_build else Work.BUILD].append(slot)
	var left: Dictionary[int, float] = {} # Relay -> build power it can still put in this step.
	_job_count = tiers[Work.REPAIR].size() + tiers[Work.RELAY_BUILD].size() + tiers[Work.BUILD].size()
	var site_most: float = site_rate() * dt
	var used: float = 0.0
	for tier: int in tiers.size():
		if tiers[tier].is_empty() or budget <= 0.0:
			continue
		var need: Dictionary[int, float] = {}
		var crews: Dictionary[int, Array] = {} # Relay -> its jobs in this tier.
		for slot: int in tiers[tier]:
			need[slot] = _need_of(slot, tier == Work.REPAIR)
			var own: float = minf(minf(site_most, need[slot]), budget)
			if own > 0.0:
				need[slot] -= own
				budget -= own
				used += own
				_put_work(slot, own, tier == Work.REPAIR)
			if need[slot] <= 0.0001:
				continue
			for relay: int in _reach_of(slot):
				if _relay_powered(relay):
					if not crews.has(relay):
						crews[relay] = []
					crews[relay].append(slot)
		for relay: int in crews:
			if not left.has(relay):
				left[relay] = build_rate_of(relay) * dt
			for _pass: int in 2: # The second pass hands on what jobs that needed little left over.
				var open: Array[int] = []
				for slot: int in crews[relay]:
					if need[slot] > 0.0001:
						open.append(slot)
				if open.is_empty() or left[relay] <= 0.0001 or budget <= 0.0:
					break
				var share: float = left[relay] / open.size()
				for slot: int in open:
					var power: float = minf(minf(share, need[slot]), budget)
					need[slot] -= power
					left[relay] -= power
					budget -= power
					used += power
					_add_leg(flow, relay, slot, power)
					if relay != Network.CORE:
						_xp[relay] = _xp.get(relay, 0.0) + power
					_put_work(slot, power, tier == Work.REPAIR)
	_work_rate = used / dt


func _put_work(slot: int, power: float, repair: bool) -> void:
	if repair:
		_put_repair(slot, power)
	else:
		_put_build(slot, power)


# Build power [param slot] still takes: its wear's worth (a repair) or what its blueprint lacks.
func _need_of(slot: int, repair: bool) -> float:
	if repair:
		return _wear.get(slot, 0.0) / repair_per_power
	return maxf(layout.remaining(slot) - _build_carry.get(slot, 0.0), 0.0)


func _put_repair(slot: int, power: float) -> void:
	if not _wear.has(slot):
		return
	var mended: float = minf(power * repair_per_power, _wear[slot])
	_wear[slot] -= mended
	_adjust_level(slot, Vector4(0.0, 0.0, 0.0, -mended))
	_note_wear(slot)
	_owed_repair += power
	if mended > 0.0:
		repaired.emit(slot, mended)


# Construction goes in whole points of progress; the fraction waits for the next step.
func _put_build(slot: int, power: float) -> void:
	if not _build_since.has(slot):
		return
	_owed_build += power
	var carry: float = _build_carry.get(slot, 0.0) + power
	var whole: int = floori(carry + 0.0001)
	_build_carry[slot] = carry - whole
	if whole > 0:
		_add_progress(slot, whole)


func _owed_total() -> float:
	var total: float = _owed_repair + _owed_build
	for kind: int in _owed_ammo:
		total += _owed_ammo[kind]
	return total


# Takes what was drawn off the pool in whole points, by use.
func _charge_pool() -> void:
	for kind: int in _owed_ammo:
		var whole: int = floori(_owed_ammo[kind])
		if whole > 0:
			_run_state.spend(whole, ResourceCatalog.POWER, "Ammo")
			_owed_ammo[kind] -= whole
			ammo_sent.emit(kind, whole)
	var repair: int = floori(_owed_repair)
	if repair > 0:
		_run_state.spend(repair, ResourceCatalog.POWER, "Repair")
		_owed_repair -= repair
		repair_sent.emit(repair)
	var build: int = floori(_owed_build)
	if build > 0:
		_run_state.spend(build, ResourceCatalog.POWER, "Construction")
		_owed_build -= build


# Transmitters that aren't dark hand their stores to the core's stock in whole units. Shipped goods
# leave the store at once (a negative delivery on the GPU), so they are never counted twice.
func _ship_stores() -> void:
	for slot: int in _stocked.keys(): # A copy: emptied ones are taken out.
		if not has_power(slot):
			continue
		var held: Vector2 = _store[slot]
		var taken: Vector2 = held.floor()
		if taken.x > 0.0:
			_run_state.earn(ResourceCatalog.RUBBLE, int(taken.x), "Transmitters")
		if taken.y > 0.0:
			_run_state.earn(ResourceCatalog.ORE, int(taken.y), "Transmitters")
		_store[slot] = held - taken
		_stocked.erase(slot)
		_adjust_level(slot, Vector4(-taken.x, -taken.y, 0.0, 0.0))
		ammo_delivered.emit(slot, -taken.x, -taken.y)


# The transmitter in [param slot] started ([param built]) or stopped relaying: only its own
# cell of the network and the cached reaches of the buildings round it change.
func _relay_changed(slot: int, built: bool) -> void:
	var cost_start: int = Time.get_ticks_usec()
	_refresh_grid() # Drops the whole cache first if something else changed the relays since.
	if built:
		network.relay_built(slot)
	else:
		network.relay_lost(slot)
	_forget_reach_near(layout.position_of(slot))
	_grid_version = network.version
	FrameCosts.add(&"network", cost_start)


# Forgets the cached reaches of the buildings within link range of [param at] (a relay there
# came or went).
func _forget_reach_near(at: Vector2) -> void:
	var reach: float = network.link_range
	for near: int in layout.slots_in_rect(Rect2(at - Vector2(reach, reach), Vector2(reach, reach) * 2.0).grow(1.0)):
		_reach.erase(near)


# Forgets the cached reaches when the relays changed.
func _refresh_grid() -> void:
	if _grid_version != network.version:
		_grid_version = network.version
		_reach.clear()


func _relay_powered(relay: int) -> bool:
	return not is_dark(relay)


# The relays within reach of [param slot] (cached until the relays change).
func _reach_of(slot: int) -> Array:
	_refresh_grid()
	if not _reach.has(slot):
		_reach[slot] = network.relays_in_reach(layout.position_of(slot))
	return _reach[slot]


# The shown flow follows what this step handed out ([param legs]: line from a relay to the
# building it fed -> build power).
func _update_flow(legs: Dictionary[Vector4, float], dt: float) -> void:
	var blend: float = clampf(dt / maxf(flow_smoothing, 0.001), 0.0, 1.0)
	for key: Vector4 in legs:
		if not _flow.has(key):
			_flow[key] = 0.0
	for key: Vector4 in _flow.keys():
		var rate: float = lerpf(_flow[key], legs.get(key, 0.0) / dt, blend)
		if rate < 0.01:
			_flow.erase(key)
		else:
			_flow[key] = rate
	_cache_links()


# Turns _flow into the arrays _draw_links hands to the renderer in a few calls.
func _cache_links() -> void:
	_link_points.clear()
	_link_colors.clear()
	_link_rates.clear()
	_link_cells.clear()
	var halo_bins: PackedInt32Array = PackedInt32Array()
	var halo_colors: PackedColorArray = PackedColorArray()
	# The same day and night: the links are drawn over the lit world, so a night boost piled up
	# into a haze over a big network (user, 2026-12-22).
	var glow: float = link_glow * 0.5
	for key: Vector4 in _flow:
		var from: Vector2 = Vector2(key.x, key.y)
		var to: Vector2 = Vector2(key.z, key.w)
		var rate: float = _flow[key]
		var busy: float = minf(rate / maxf(flow_full, 0.001), 1.0)
		var color: Color = link_load_colors.sample(busy)
		var cell: Vector2i = Vector2i((from / DOT_CELL).floor())
		if not _link_cells.has(cell):
			_link_cells[cell] = []
		_link_cells[cell].append(_link_rates.size()) # An Array is shared, so this changes the stored one.
		_link_points.append(from)
		_link_points.append(to)
		_link_rates.append(rate)
		_link_colors.append(Color(color, lerpf(0.3, 0.9, minf(busy * 4.0, 1.0))))
		var strength: float = minf(busy * 2.0, 1.0)
		var glows: bool = strength > 0.0 and glow > 0.0
		halo_bins.append(mini(int(strength * HALO_BINS), HALO_BINS - 1) if glows else -1)
		halo_colors.append(Color(color, glow * strength))
	# Halos in a few width bins, so each bin is one draw call per layer.
	_halo_points.resize(HALO_BINS)
	_halo_colors.resize(HALO_BINS * 2)
	for bin: int in HALO_BINS:
		var points: PackedVector2Array = PackedVector2Array()
		var wide: PackedColorArray = PackedColorArray()
		var narrow: PackedColorArray = PackedColorArray()
		for i: int in halo_bins.size():
			if halo_bins[i] != bin:
				continue
			points.append(_link_points[i * 2])
			points.append(_link_points[i * 2 + 1])
			var color: Color = halo_colors[i]
			wide.append(Color(color, color.a * 0.35))
			narrow.append(Color(color, color.a * 0.6))
		_halo_points[bin] = points
		_halo_colors[bin] = wide
		_halo_colors[HALO_BINS + bin] = narrow


# Adds [param power] to the line from [param relay] to [param slot] in [param legs] (nothing for
# a transmitter feeding itself).
func _add_leg(legs: Dictionary[Vector4, float], relay: int, slot: int, power: float) -> void:
	if relay == Network.NONE or relay == slot:
		return
	var key: Vector4 = _link_key(network.position_of(relay), layout.position_of(slot))
	legs[key] = legs.get(key, 0.0) + power


static func _link_key(from: Vector2, to: Vector2) -> Vector4:
	return Vector4(from.x, from.y, to.x, to.y)


func _boost() -> float:
	return overdrive_boost if overdrive else 1.0


# Sorts the relays again after transmitters changed (finished, wrecked, moved).
func _rebuild_network() -> void:
	var cost_start: int = Time.get_ticks_usec()
	network.rebuild(layout)
	FrameCosts.add(&"network", cost_start)


## Test helper (scenario tests, MCP): finishes [param slot]'s construction at once, as if the
## last build power went in. A turret is built empty and refills as usual.
func debug_complete(slot: int) -> void:
	if layout.has(slot) and not layout.is_built(slot):
		_add_progress(slot, layout.remaining(slot))


# Whole points of build power go into a blueprint; the last one finishes it.
func _add_progress(slot: int, amount: int) -> void:
	if not layout.has(slot):
		return
	if layout.add_progress(slot, amount):
		_build_since.erase(slot)
		_build_carry.erase(slot)
		_ruined.erase(slot)
		_wear[slot] = 0.0
		if BuildingCatalog.uses_ammo(layout.kind_of(slot)):
			_ammo[slot] = 0.0 # Built empty: it refills (a refinery: fuels up) next.
			_note_ammo(slot)
			if layout.kind_of(slot) == BuildingCatalog.REFINERY:
				_refineries[slot] = true
			if BuildingCatalog.is_turret(layout.kind_of(slot)) and not _xp.has(slot):
				_xp[slot] = 0.0 # A rebuilt ruin keeps its XP.
		elif BuildingCatalog.has_store(layout.kind_of(slot)):
			_store[slot] = Vector2.ZERO
		elif layout.kind_of(slot) == BuildingCatalog.EXTRACTOR:
			_extractors[slot] = true
		_emit_built(slot)
		if layout.kind_of(slot) == BuildingCatalog.TRANSMITTER:
			_relay_changed(slot, true) # A finished transmitter extends the network; nothing else does.


# Hands a built building to the GPU world with what it holds.
func _emit_built(slot: int) -> void:
	var held: Vector2 = _store.get(slot, Vector2(_ammo.get(slot, 0.0), 0.0))
	if slot < _levels.size(): # What was read before is about another building or another life.
		_levels[slot] = Vector4(held.x, held.y, _xp.get(slot, 0.0), _wear.get(slot, 0.0))
	building_built.emit(slot, layout.position_of(slot), layout.kind_of(slot), held.x, held.y,
		_xp.get(slot, 0.0), _wear.get(slot, 0.0))


## A turret's level (TurretLevels) or a transmitter's (RelayLevels); 0 for anything else.
func level_of(slot: int) -> int:
	if layout.has(slot) and layout.kind_of(slot) == BuildingCatalog.TRANSMITTER:
		return RelayLevels.level_of(_xp.get(slot, 0.0))
	return TurretLevels.level_of(_xp.get(slot, 0.0))


func _draw() -> void:
	var cost_start: int = Time.get_ticks_usec()
	# Only what is on screen, and the small marks only when zoomed in enough to see them: the
	# whole base used to be walked every frame (259 ms a frame at 100k buildings, 2026-12-23).
	var to_screen: Transform2D = get_viewport().get_canvas_transform() * get_global_transform()
	var view: Rect2 = to_screen.affine_inverse() * get_viewport_rect()
	var detail: bool = to_screen.get_scale().x >= detail_min_zoom
	_draw_links(view, detail)
	if detail:
		_draw_marks(view)
	else:
		_draw_blueprints(view)
	FrameCosts.add(&"buildings_draw", cost_start)


# A line from each relay to what it is building or repairing now, colored
# by the build power going along it; idle relays draw nothing. Busy
# lines glow: soft wide halos first, so the lines stay crisp on top. The lines come ready from
# _cache_links, a few draw calls for any number of them.
func _draw_links(view: Rect2, detail: bool) -> void:
	for layer: int in 2:
		var share: float = 1.0 if layer == 0 else 0.5
		for bin: int in _halo_points.size():
			if _halo_points[bin].is_empty():
				continue
			var strength: float = (bin + 0.5) / HALO_BINS
			draw_multiline_colors(_halo_points[bin], _halo_colors[layer * HALO_BINS + bin],
				link_glow_width * share * lerpf(0.5, 1.0, strength))
	if not _link_points.is_empty():
		draw_multiline_colors(_link_points, _link_colors, 0.3)
	if detail:
		_draw_flow_dots(view)


# Dots moving outward along each link on screen with flow, one per 1 / flow_dots_per_power
# build power: as far apart as a dot travels between two of them (at least 1.5 px).
func _draw_flow_dots(view: Rect2) -> void:
	var speed: float = flow_dot_speed
	# Links are at most link_range long, so a link starting a cell outside the view can still
	# cross it.
	var low: Vector2i = Vector2i(((view.position - Vector2.ONE * link_range) / DOT_CELL).floor())
	var high: Vector2i = Vector2i((view.end / DOT_CELL).floor())
	for y: int in range(low.y, high.y + 1):
		for x: int in range(low.x, high.x + 1):
			for i: int in _link_cells.get(Vector2i(x, y), []):
				var from: Vector2 = _link_points[i * 2]
				var to: Vector2 = _link_points[i * 2 + 1]
				var length: float = from.distance_to(to)
				if length <= 0.0 or _link_rates[i] <= 0.0:
					continue
				var gap: float = maxf(speed / maxf(_link_rates[i] * flow_dots_per_power, 0.001), 1.5)
				var along: float = fmod(_clock * speed, gap)
				while along < length:
					draw_rect(Rect2(from.lerp(to, along / length) - Vector2(0.4, 0.4), Vector2(0.8, 0.8)), POWER_COLOR)
					along += gap


# Blueprint outlines on screen, zoomed out: the view holds more buildings than there are
# blueprints then, so this walks the blueprints.
func _draw_blueprints(view: Rect2) -> void:
	var area: Rect2 = view.grow(BuildingLayout.BODY)
	for slot: int in _build_since:
		var at: Vector2 = layout.position_of(slot)
		if area.has_point(at):
			_draw_blueprint(slot, at, false)


# One blueprint's outline, with its progress bar when [param with_bar].
func _draw_blueprint(slot: int, at: Vector2, with_bar: bool) -> void:
	var half: float = BuildingLayout.BODY * 0.5
	var color: Color = BuildingCatalog.COLORS[layout.kind_of(slot)]
	if _ruined.has(slot):
		color = color.lerp(RUIN_COLOR, 0.6)
	var outline: Color = Color(color, BLUEPRINT_ALPHA if not _unpaid.has(slot) else BLUEPRINT_ALPHA * 0.5)
	draw_rect(Rect2(at - Vector2(half, half), Vector2(BuildingLayout.BODY, BuildingLayout.BODY)), outline, false, 0.25)
	if with_bar:
		_draw_bar(at, float(layout.progress_of(slot)) / maxf(layout.cost_of(slot), 1.0), color)


# Zoomed in: the buildings on screen with their marks: blueprint outlines and progress, the
# ammo, store and HP bars, and level dots.
func _draw_marks(view: Rect2) -> void:
	for slot: int in layout.slots_in_rect(view.grow(BuildingLayout.BODY)):
		var at: Vector2 = layout.position_of(slot)
		var kind: int = layout.kind_of(slot)
		if _build_since.has(slot):
			_draw_blueprint(slot, at, true)
		# Ammo bar under each turret running low.
		if _ammo.has(slot):
			var share: float = _ammo[slot] / maxf(magazine_of(kind), 1.0)
			if share < ammo_bar_below:
				_draw_bar(at, share, AMMO_COLOR)
		# Store bar under each transmitter holding something (ore if any, else rubble).
		if _store.has(slot):
			var held: Vector2 = _store[slot]
			var holds_ore: bool = held.y >= 1.0
			if holds_ore or held.x >= 1.0:
				var held_share: float = (held.y if holds_ore else held.x) / store_size()
				_draw_bar(at, held_share, ORE_COLOR if holds_ore else RUBBLE_COLOR)
		# HP bar (second row) under each badly damaged building.
		if _wear.has(slot):
			var hp_share: float = hp_of(slot) / BuildingCatalog.HP[kind]
			if hp_share < hp_bar_below:
				_draw_bar(at, hp_share, HP_LOW_COLOR.lerp(HP_FULL_COLOR, hp_share), 1)
		# Level dots along the top edge of each turret and transmitter that has levelled up.
		if _xp.has(slot):
			var corner: Vector2 = at - Vector2(BuildingLayout.BODY, BuildingLayout.BODY) * 0.5
			for i: int in level_of(slot):
				draw_rect(Rect2(corner + Vector2(0.15 + i * 1.0, 0.15), Vector2(0.7, 0.7)), Color(0.0, 0.0, 0.0, 0.7))
				draw_rect(Rect2(corner + Vector2(0.3 + i * 1.0, 0.3), Vector2(0.4, 0.4)), LEVEL_COLOR)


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
