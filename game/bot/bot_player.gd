class_name BotPlayer
extends Node2D
## A simple bot that plays the run (user, 2026-12-15): switch it on in a normal game and watch.
## It acts only through what a player can do: buying buildings where they could place them
## (Buildings.buy, on open ground (fog is fine, rock is not), in reach of a relay), buying upgrades (RunState) and
## nothing else. It is a rule-based "utility" player: every think_seconds of game time it looks
## at the run and takes the most urgent action it can afford.
##
## Where it fights: the activity map (user, 2026-12-15; it replaced looking for openings in
## the fog picture, which found nothing once the hollow was dug wide open). Heat is the damage
## enemies take, where they take it, fading with time; the hot spots are its fronts. Before any fighting it rings the core with a few guns, so the
## first wave shows where the action is. Each front gets a transmitter chain from the core,
## turrets packed round the hot spot (the most on its far side from the core, toward the
## enemy, so the front creeps out to meet them), and a transmitter out to any pile of drops
## its network doesn't reach yet (transmitters pick up what lies within their link range).
## Generators go on the core's cold side when build power runs low. It still
## builds only where it can see (the fog picture, set_visibility).
##
## Goals added after its first long run (lost in W10: no ore, flyers over the rock; user,
## 2026-12-15): **ore miners**, turrets against the hollow's rim away from the fronts digging a
## square of rock the bot marks ahead of them (2026-12-21: extractors are gone, turrets are the
## only miners), each moving out along its ray as the rock opens; **air defense**, a
## ring of guns (and pulses) round the core on the side the nests are, since flyers come
## straight over the rock; and **expeditions**: once home holds, a transmitter chain grows from
## the relay nearest the closest nest toward it (out through the tunnel; along the cocoon when
## the tunnel leads away), guarded by a gun or two at each relay outside the hollow, and a
## strike group is built in range of the nest to destroy it.
##
## While on, it draws its fronts in the world and says what it last did (status label).

## What the bot just did or is waiting for (the status label shows it).
signal status_changed(text: String)

## How it plays (BotProfile: turret wants, economy, air ring, expeditions). Defaults to the
## profile picked in the debug panel (chosen_profile), so it survives restarts.
@export var profile: BotProfile
@export var think_seconds: float = 0.5
@export_group("Fronts")
## At most this many fronts (hot spots on the activity map), at least front_spacing apart.
@export var max_fronts: int = 4
@export var front_spacing: float = 40.0
## A cell is a front once its heat reaches this and front_heat_share of the hottest cell's.
@export var front_min_heat: float = 8.0
@export_range(0.0, 1.0, 0.05) var front_heat_share: float = 0.2
## Before any fighting: this many guns round the core, this far out, to find the action.
@export var opening_guns: int = 4
@export var opening_ring: float = 14.0
## Turrets go nearest the point this far past the hot spot, away from the core (toward the
## enemy), so the front creeps out to meet them.
@export var front_push: float = 12.0
## How far past the rim a tunnel's mouth is taken to be (the expedition heads out through it).
@export var opening_depth: float = 6.0
## Spacing of the transmitter chain out to a front (under the link range).
@export var relay_step: float = 20.0
## A front's chain hops a link's reach less this, so the new relay still links if it lands a
## little off its spot.
@export var relay_margin: float = 6.0
## Trunk relief (user, 2026-12-23): a link between two relays that has run at trunk_full_load
## or more for trunk_full_seconds (game s) gets a twin transmitter beside its outer end,
## trunk_twin_offset px to the side, so packets have a second way of the same length (they take
## the less busy link). At most trunk_twins_max twins beside one relay (one each side).
@export_range(0.0, 1.0, 0.05) var trunk_full_load: float = 0.9
@export var trunk_full_seconds: float = 8.0
@export var trunk_twin_offset: float = 7.0
@export var trunk_twins_max: int = 2
## A building the bot moved stays put at least this long (game s), so fronts that flicker
## don't send relays and generators back and forth.
@export var move_cooldown: float = 60.0
## No new buildings while the blueprints still need more build power than the network makes
## in this many seconds (only generators, which make more of it).
@export var backlog_seconds: float = 20.0
## Generators kept by the core (air ring, miners); the rest stand at the fronts, so their
## packets reach the turrets without all squeezing down the core's trunk link.
@export var home_generators: int = 3
## A front this far from the core or more gets its own generators.
@export var generator_front_distance: float = 40.0
## Turrets waiting starved_seconds or more for ammo, as a share of all turrets, that count as
## build power running short (surface run 2026-12-22: the pool sat full at 96/100 while 33 of
## 51 turrets were empty, so the bot never built a generator).
@export_range(0.0, 1.0, 0.05) var starved_share: float = 0.2
@export var starved_seconds: float = 3.0
## Packets per second (core and generators) kept per turret: a firing turret burns about 0.8
## (Riveter, Drill, Charge) to 1.6 (Sprayer), and a surge empties a magazine in ~10 s, so supply
## has to grow with the turrets before the fight, not after (same run: 63 turrets on 17/s).
@export var packets_per_turret: float = 0.5
## Units of loose rubble and ore a cell must hold before a transmitter goes out to it.
@export var drop_min_units: float = 10.0
## Kept between a sleeping den's wake radius and the nearest new building (a den woken by
## accident poured 2,018 enemies onto run 15's base).
@export var den_margin: float = 6.0
## Piles it tries per think, richest first.
@export var drop_tries: int = 4
## A pile it couldn't cover (no room, no link) is skipped this long (game s).
@export var drop_retry: float = 30.0
## Turrets go within this radius of the front point.
@export var front_radius: float = 20.0
## A search that found no room is not repeated for this long (game s), unless a building was
## removed or moved or a transmitter added (late in a run full fronts were searched every think).
@export var spot_retry: float = 5.0
## Front turrets past the rim line the tunnel's walls, keeping a lane this wide (px) open down
## its middle for enemies to walk (rather than bite through) and for the expedition's relays.
@export var open_lane: float = 12.0
@export_group("Ore")
## An opening this close (degrees) to one of its miners is the miner's own cut, not a front.
@export var miner_pocket_degrees: float = 20.0
## Miners keep this far (degrees) from fronts and from each other.
@export var miner_spacing_degrees: float = 45.0
## After this long (game s) a miner has dug most of its square: it moves out by miner_step.
@export var miner_seconds: float = 90.0
@export var miner_step: float = 12.0
## The square of rock marked for a miner: this wide (px), its middle this far out past the miner.
@export var miner_square: int = 13
@export var miner_reach: float = 9.0
## Miners go no deeper than this past the rim (px), so they don't cut through to the outside.
@export var miner_depth: float = 48.0
## Off the cave map (no rim round the core) miners look for rock this far from the core (px).
@export var miner_search: float = 140.0
## A patch is worth a miner when at least this many of its 25 sampled pixels are rock.
@export var miner_rock_min: int = 6
@export_group("Air")
## The ring's distance from the core and the share of pulses in it (once unlocked).
@export var air_radius: float = 16.0
@export_group("Upgrades")
## Storage for a resource is bought once it holds this share of its cap.
@export_range(0.5, 1.0, 0.05) var storage_at: float = 0.85
@export_group("Expedition")
## A new relay must bring the chain this much closer to the nest (px), or it heads outward.
@export var min_progress: float = 8.0
## A new relay is at least this share of relay_step from the last (whole hops, not a clump).
@export var min_hop: float = 0.65
## Within this distance of the nest the chain stops and a strike group is built.
@export var strike_distance: float = 24.0
@export_group("Dig out")
## In the closed cave world, while every nest is sealed, the bot marks a corridor this wide (px)
## from the hollow to the nearest nest and walks one turret (the digger) down it; turrets dig
## marked rock in their range whenever nothing else needs shooting.
@export var dig_width: int = 7
## The digger moves this far along the corridor once the ground there is open.
@export var dig_step: float = 8.0
## Seconds after switching on before it decides the world is sealed (the open read comes
## from the GPU about once a second; on other maps nests are open from the start).
@export var dig_after: float = 3.0
@export_group("Prospecting")
## In the cave world, once home holds, the bot digs out to sealed burrows and sleeping dens, one
## at a time, nearest first (user, 2026-12-17: they are where the special resources are; each
## pocket holds a deposit). It camps turrets at the corridor's end before breaking in.
@export var prospect: bool = true
## The corridor halts this far short of a burrow while the camp is built (a den: outside its
## wake circle).
@export var burrow_gap: float = 30.0
## Breaking in, the digger stops this far short of the target: its range reaches into the pocket.
@export var break_in_gap: float = 16.0
## Strike turrets against an awake den stand about this far from it (railgun and mortar range).
@export var strike_gap: float = 24.0
## A target the digger hasn't got closer to for this long (game s) is given up for another.
@export var dig_patience: float = 240.0

## The profiles the debug panel offers, in its order (game/bot/profiles/).
const PROFILES: Array[BotProfile] = [
	preload("res://game/bot/profiles/balanced.tres"),
	preload("res://game/bot/profiles/expander.tres"),
	preload("res://game/bot/profiles/greedy.tres"),
]
## Which of PROFILES plays; kept across restarts like stay_on. Greedy economy by default (user,
## 2026-12-15).
const DEFAULT_PROFILE: int = 2
static var chosen_profile: int = DEFAULT_PROFILE

## Rubble upgrades, bought once the turrets wanted are placed and the reserve stays.
const RUBBLE_PLAN: Array[int] = [UpgradeCatalog.DEBRIS_EFFICIENCY, UpgradeCatalog.LINK_CAPACITY,
	UpgradeCatalog.AMMO_EFFICIENCY, UpgradeCatalog.MAGAZINE_SIZE, UpgradeCatalog.PACKET_RATE, UpgradeCatalog.PACKET_SIZE,
	UpgradeCatalog.GENERATOR_DESIGN, UpgradeCatalog.PACKET_SPEED, UpgradeCatalog.LINK_RANGE,
	UpgradeCatalog.CORE_OUTPUT]

## Shows the status (in the scene; absent when the bot is made in code, e.g. tests).
@onready var status_label: Label = get_node_or_null("Overlay/Status")

var active: bool = false
## Stays on across restarts (R, a new map), so it can play run after run.
static var stay_on: bool = false
var wave: int = 0
## Why the expedition isn't growing ("" when it is or hasn't started); in the wave summary.
var expedition_note: String = ""
## Fronts found at the last think: the activity map's hot spots (world positions).
var fronts: Array[Vector2] = []
## Where the fighting is (main hands it down; null: no fronts, only the opening ring).
var activity: ActivityMap
## The heat overlay's colors: a few hits, and the hottest front.
const HEAT_COOL: Color = Color(1.0, 0.75, 0.35)
const HEAT_HOT: Color = Color(0.55, 0.0, 0.02)
## Rubble and ore bits lying out past the core's pickup, units per cell (main refreshes it
## from GpuWorld.drops_seen); transmitters are placed to reach it.
var drops: ActivityMap

var _run_state: RunState
var _buildings: Buildings
# Everything the bot changes goes through here, with the player's rules (PlayerActions).
var _actions: PlayerActions
var _center: Vector2 = Vector2.ZERO
var _world_size: int = 0
var _hollow: float = 0.0
var _visibility: PackedByteArray = PackedByteArray()
var _think_left: float = 0.0
var _status: String = ""
var _last_placed: Vector2 = Vector2.INF
var _last_slot: int = BuildingLayout.NO_BUILDING
var _flash: float = 0.0
## Game seconds since the bot was switched on (miners time their moves with it).
var _clock: float = 0.0
var _miners_cache: Array[int] = []
var _miners_valid: bool = false
# The buildings counted once per decision (_census): slots per kind and turret positions. Many
# rules ask "how many near here"; each used to walk every building.
var _census_valid: bool = false
var _kind_slots: Array[Array] = []
var _turret_at: PackedVector2Array = PackedVector2Array()
# Searches that found no room: key -> Vector3(when, layout.freed, transmitters then).
var _no_room: Dictionary[String, Vector3] = {}
# Grid offsets (SPOT_STEP apart) out to SPOT_REACH, nearest first, and their lengths: a
# search walks them outward from where it wants the building and stops at the first fit.
const SPOT_STEP: float = 2.0
const SPOT_REACH: float = 100.0
static var _offsets: PackedVector2Array = PackedVector2Array()
static var _offset_lengths: PackedFloat32Array = PackedFloat32Array()
var _turn: int = 0
## Miner slot (a turret digging the rim) -> when it was placed or last moved.
var _miner_since: Dictionary[int, float] = {}
var _miner_mark: Dictionary[int, Vector2] = {} # Off the cave map: the rock patch each miner digs.
var _rock_failed: Dictionary[Vector2, float] = {} # Rock patches no miner could reach, and when.
var _no_rock_at: float = -INF # When the last search for rock found none.
var _masks: WorldMasks = null
# Slot -> when the bot last moved it (see move_cooldown).
var _moved_at: Dictionary[int, float] = {}
# Drop cell middle -> when covering it last failed (see drop_retry).
var _drop_failed: Dictionary[Vector2, float] = {}
# Full relay link (its two end points) -> since when it has been full (see trunk_full_seconds).
var _link_full_since: Dictionary[Vector4, float] = {}
var _dens: Array[Vector2] = []
var _den_reach: float = 0.0
# Set by _build when rubble is being saved for a generator: rubble upgrades wait too.
var _saving: bool = false
## Nests on the map: slot -> position (main hands them down from NestDirector).
var _nests: Dictionary[int, Vector2] = {}
## The cave world (main sets it): the bot prospects (digs out to burrows and dens) instead of
## sending expeditions over open ground.
var caves: bool = false
## How many nests have a path to the core (NestDirector.sources_changed), and which slots.
var _open_nests: int = 0
var _open_slots: Dictionary[int, float] = {}
## Dens not yet empty shells, asleep or awake (main, with set_dens).
var _standing_dens: Array[Vector2] = []
## Digging: the burrow or den the corridor is marked toward (Vector2.INF: none yet), which kind,
## the digger, how far from the core it walks for now, whether the camp is done and it is
## breaking in, and when it last got closer.
var _dig_target: Vector2 = Vector2.INF
var _dig_den: bool = false
var _digger: int = BuildingLayout.NO_BUILDING
var _dig_stop: float = 0.0
var _breaking_in: bool = false
var _dig_since: float = 0.0
## Targets given up on (the digger stuck for dig_patience).
var _dig_skipped: Dictionary[Vector2, bool] = {}
## The den the bot means to wake (breaking in): building near it is allowed.
var _wake_ok: Vector2 = Vector2.INF


func _init() -> void:
	profile = PROFILES[clampi(chosen_profile, 0, PROFILES.size() - 1)]


func _ready() -> void:
	if stay_on:
		set_active.call_deferred(true)


## Hands down the run, the buildings the bot reads and the actions it plays through.
func setup(run_state: RunState, buildings: Buildings, actions: PlayerActions, center: Vector2, world_size: int,
		hollow: float) -> void:
	_run_state = run_state
	_buildings = buildings
	_actions = actions
	_center = center
	_world_size = world_size
	_hollow = hollow


## The fog picture (GpuWorld.sight_read, real even with fog off): bit 1 of each pixel's first
## byte is "ground seen".
func set_visibility(data: PackedByteArray) -> void:
	_visibility = data


## The nests on the map (slot -> position), the expedition's targets.
func set_nests(nests: Dictionary[int, Vector2]) -> void:
	_nests = nests


## The nests with a path to the core (slot -> direction); none open = dig out (see _dig).
func set_open_nests(nests: Dictionary[int, float]) -> void:
	_open_nests = nests.size()
	_open_slots = nests


## The dens not yet emptied, asleep or awake (main, once a second): prospecting targets.
func set_standing_dens(positions: Array[Vector2]) -> void:
	_standing_dens = positions


## The sleeping dens and how close a building may come before one wakes (main, once a second).
func set_dens(positions: Array[Vector2], wake_radius: float) -> void:
	_dens = positions
	_den_reach = wake_radius + den_margin


func set_wave(number: int) -> void:
	wave = number
	if active:
		print(summary())


## One log line on how the bot stands (printed at each wave start while it plays).
func summary() -> String:
	_changed()
	var kinds: PackedStringArray = []
	for kind: int in BuildingCatalog.NAMES.size():
		var built: int = _count(kind)
		if built > 0:
			kinds.append("%d %s" % [built, BuildingCatalog.NAMES[kind].to_lower()])
	var bought: PackedStringArray = []
	for track: int in UpgradeCatalog.count():
		if _run_state.upgrade_level(track) > 0:
			bought.append("%s %d" % [UpgradeCatalog.NAMES[track], _run_state.upgrade_level(track)])
	var reach: String = ""
	if caves:
		reach = "digging to nothing" if _dig_target == Vector2.INF else "digging to the %s %s, %d px out%s" % [
			WavePlan.direction_name((_dig_target - _center).angle()), "den" if _dig_den else "burrow",
			roundi(_dig_target.distance_to(_center)), ", breaking in" if _breaking_in else ""]
		reach += ", gave up on %d" % _dig_skipped.size() if not _dig_skipped.is_empty() else ""
	else:
		var target: Vector2 = _target_nest()
		reach = "no nest" if target == Vector2.INF else "nearest nest %d px from the chain" % roundi(_expedition_tip(target).distance_to(target))
		if not expedition_note.is_empty():
			reach += " (%s)" % expedition_note
	return "Bot W%d (%s): %s | %d miners, %d air | rubble %d, ore %d, power %d | fronts %d, %s | upgrades: %s" % [wave, profile.display_name, ", ".join(kinds),
		_miners().size(), _air_turrets(), _run_state.amount_of(ResourceCatalog.RUBBLE), _run_state.amount_of(ResourceCatalog.ORE),
		_run_state.amount_of(ResourceCatalog.POWER), fronts.size(), reach, ", ".join(bought) if not bought.is_empty() else "none"]


## Plays with PROFILES[[param index]] from now on (and after restarts).
func use_profile(index: int) -> void:
	chosen_profile = clampi(index, 0, PROFILES.size() - 1)
	profile = PROFILES[chosen_profile]
	_say("Profile: %s" % profile.display_name)


static func profile_names() -> PackedStringArray:
	var names: PackedStringArray = []
	for preset: BotProfile in PROFILES:
		names.append(preset.display_name)
	return names


func set_active(on: bool) -> void:
	active = on
	stay_on = on
	_think_left = 0.0
	_say("Bot on" if on else "")
	queue_redraw()


func _physics_process(delta: float) -> void:
	if _flash > 0.0:
		_flash = maxf(_flash - delta, 0.0)
		queue_redraw()
	if not active or delta <= 0.0:
		return
	_clock += delta
	_think_left -= delta
	if _think_left <= 0.0:
		_think_left = think_seconds
		think()


## One decision: refresh the fronts, buy upgrades it can, then take the most urgent building
## action. Returns what it did ("" for nothing).
func think() -> String:
	var cost_start: int = Time.get_ticks_usec()
	_miners_valid = false
	_census_valid = false
	if _visibility.is_empty():
		_say("Waiting for sight")
		FrameCosts.add(&"bot", cost_start)
		return ""
	fronts = activity.hot_spots(max_fronts, front_min_heat, front_heat_share, front_spacing) if activity != null \
		else ([] as Array[Vector2])
	queue_redraw()
	var did: String = _dig_to(true) if _sealed() else ""
	# Before any fighting in the cave world the corridor's mouth is where it will come from.
	if fronts.is_empty() and _dig_target != Vector2.INF:
		fronts = [_center + _center.direction_to(_dig_target) * (_hollow - 6.0)]
	if did.is_empty():
		did = _build() if not fronts.is_empty() else _opening_ring()
	var bought: String = _buy_upgrades(did.is_empty())
	if not bought.is_empty():
		did = bought if did.is_empty() else "%s; %s" % [did, bought]
	if not did.is_empty():
		_say(did)
	FrameCosts.add(&"bot", cost_start)
	return did


# Before any fighting: guns spread round the core, so the first wave lights up the map.
func _opening_ring() -> String:
	var have: int = _count_turrets_near(_center, opening_ring + 8.0)
	if have >= opening_guns:
		# Waiting for the action: start the income (surface run 2026-12-22: no front for waves).
		return _mine() if _miners().size() < profile.miners_base else ""
	for i: int in opening_guns:
		var at: Vector2 = _center + Vector2.from_angle(TAU * (have + i) / opening_guns) * opening_ring
		if _place_near(at, 6.0, BuildingCatalog.GUN, at) != Vector2.INF:
			return "Gun round the core to find the action (%d / %d)" % [have + 1, opening_guns]
	return ""


# The most urgent building action it can take.
func _build() -> String:
	var turrets: int = _count_turrets()
	# Build power running short: a generator by the core.
	# Blueprints piling up count as short too, and generators still waiting to be built count as
	# had. One it can't afford yet is saved for: rubble spent on more blueprints would only
	# wait for build power that isn't there.
	_saving = false
	# A trunk running full holds up everything behind it, generators included: double it first
	# (a transmitter is cheap, and transmitter blueprints are built before anything else).
	var relief: String = _relieve_trunk()
	if not relief.is_empty():
		return relief
	var power_share: float = float(_run_state.amount_of(ResourceCatalog.POWER)) / maxf(_run_state.capacity_of(ResourceCatalog.POWER), 1.0)
	var backlog: int = _buildings.backlog()
	var swamped: bool = backlog > _buildings.power_rate() * backlog_seconds
	var starved: bool = (turrets > 0 and _buildings.ammo_waiting(starved_seconds) > turrets * starved_share) \
		or _buildings.packet_rate() + (_count(BuildingCatalog.GENERATOR) - _buildings.generator_count()) \
			* _buildings.generator_packet_rate < turrets * packets_per_turret
	if (power_share < profile.power_low or swamped or starved) \
			and _count(BuildingCatalog.GENERATOR) < maxi(1, roundi(turrets * profile.generators_per_turret)):
		var spot: Vector2 = _generator_spot()
		var at: Vector2 = _place_near(spot, 22.0, BuildingCatalog.GENERATOR, spot)
		if at == Vector2.INF and spot != _center - _front_dir(0) * 14.0:
			at = _place_near(_center - _front_dir(0) * 14.0, 22.0, BuildingCatalog.GENERATOR, _center)
		if at != Vector2.INF:
			return "Generator (turrets short of ammo)" if starved else "Generator (build power low)"
		if not _run_state.can_afford(_buildings.placement_cost(BuildingCatalog.GENERATOR)):
			_saving = true
			return "Saving %d rubble for a generator" % _buildings.placement_cost(BuildingCatalog.GENERATOR)
	var moved: String = _move_generator_out()
	if not moved.is_empty():
		return moved
	if swamped:
		return "Waiting for construction (%d build power queued)" % backlog
	# Each front: its transmitter chain first, then turrets, then pickup relays.
	var want: int = profile.turrets_base + roundi(profile.turrets_per_wave * wave)
	for index: int in fronts.size():
		var chain: String = _extend_chain(index)
		if not chain.is_empty():
			return chain
	var front: int = _neediest_front()
	# Income: the core picks up the hollow itself and every transmitter what lies within its link
	# range; the richest pile on the drops map out of reach of them all gets a transmitter (it
	# then also reaches the piles round it). Only once a few turrets stand.
	if turrets >= 4:
		var pickup: float = _buildings.network.link_range - 1.0 # A pixel short, to be sure.
		for target: Vector2 in _drop_targets():
			var lane: Vector2 = _front_dir(_nearest_front(target))
			if _place_near(target, pickup, BuildingCatalog.TRANSMITTER, target, INF, lane) != Vector2.INF:
				return "Transmitter for the drops at (%d, %d)" % [target.x, target.y]
			# Short of rubble isn't the pile's fault: only no room or no link skips it.
			if _run_state.can_afford(_buildings.placement_cost(BuildingCatalog.TRANSMITTER)):
				_drop_failed[target] = _clock # No room or no link there: try other piles for a while.
	# Flyers come straight over the rock: a ring round the core, facing the nests.
	var air: String = _air_defense()
	if not air.is_empty():
		return air
	var front_turrets: int = turrets - _air_turrets() - _away_turrets() - _diggers_home()
	# Once the front is mostly manned, every other think goes to the expedition first, so the
	# turret quota (which grows every wave) doesn't starve it of rubble forever.
	_turn += 1
	if wave >= profile.expedition_from_wave and front_turrets >= want * profile.expedition_share and _turn % 2 == 0:
		var early: String = _reach_out()
		if not early.is_empty():
			return early
	# Income before the turret quota (surface run 2026-12-22: saving for the next front turret
	# every wave kept it from ever building a miner): the first miners_base go in once the
	# opening guns stand.
	if _miners().size() < profile.miners_base and front_turrets >= opening_guns:
		var first_mine: String = _mine()
		if not first_mine.is_empty():
			return first_mine
	if front_turrets < want:
		var kind: int = _next_turret_kind()
		if _place_turret(front, kind):
			return "%s at the %s front (%d / %d)" % [BuildingCatalog.NAMES[kind], _front_name(front), front_turrets + 1, want]
		# Saving up for it; but a front with no room left lets the rest go on.
		if not _run_state.can_afford(_buildings.placement_cost(kind)):
			return ""
	# Ore: miners cutting the rim.
	var mine: String = _mine()
	if not mine.is_empty():
		return mine
	# Home holds: reach out toward the nearest nest.
	if wave >= profile.expedition_from_wave:
		var out: String = _reach_out()
		if not out.is_empty():
			return out
	# Rubble piling up: one more turret.
	var spare: int = _run_state.amount_of(ResourceCatalog.RUBBLE) - profile.reserve_rubble * 3
	if spare > BuildingCatalog.RUBBLE_COSTS[BuildingCatalog.RAIL] * 2:
		var kind: int = _next_turret_kind()
		if _place_turret(front, kind):
			return "Extra %s (rubble to spare)" % BuildingCatalog.NAMES[kind]
	return ""


# Trunk relief: a relay link full for trunk_full_seconds gets a twin transmitter beside its
# outer end (the one farther from the core), still in reach of the inner end, so the network
# finds a second way of the same length and packets split over both. Along a chain that is full
# all the way, the twins grow a parallel trunk, a link at a time. "" when nothing is placed.
func _relieve_trunk() -> String:
	var full: Array[PackedVector2Array] = _buildings.full_relay_links(trunk_full_load)
	var still: Dictionary[Vector4, float] = {}
	for link: PackedVector2Array in full:
		var key: Vector4 = Vector4(link[0].x, link[0].y, link[1].x, link[1].y)
		still[key] = _link_full_since.get(key, _clock)
	_link_full_since = still
	if not _run_state.can_afford(_buildings.placement_cost(BuildingCatalog.TRANSMITTER)):
		return ""
	var reach: float = _buildings.network.link_range
	for link: PackedVector2Array in full:
		var key: Vector4 = Vector4(link[0].x, link[0].y, link[1].x, link[1].y)
		if _clock - _link_full_since[key] < trunk_full_seconds:
			continue
		var outer: Vector2 = link[0] if link[0].distance_to(_center) > link[1].distance_to(_center) else link[1]
		var inner: Vector2 = link[1] if outer == link[0] else link[0]
		if outer == _center:
			continue
		var twins: int = 0
		for slot: int in _slots_of(BuildingCatalog.TRANSMITTER):
			var at: Vector2 = _buildings.layout.position_of(slot)
			if at != outer and at.distance_to(outer) <= trunk_twin_offset + 4.0 and at.distance_to(inner) <= reach:
				twins += 1
		if twins >= trunk_twins_max:
			continue
		var side: Vector2 = inner.direction_to(outer).orthogonal() * trunk_twin_offset
		for spot: Vector2 in [outer + side, outer - side]:
			# A spot within 3 px of the aim must still reach the inner end.
			if spot.distance_to(inner) > reach - 4.0 or _count_near(spot, 4.0, BuildingCatalog.TRANSMITTER) > 0:
				continue
			if _place_near(spot, 3.0, BuildingCatalog.TRANSMITTER, spot) != Vector2.INF:
				_link_full_since[key] = _clock # Give the twin time to be built and take its share.
				return "Transmitter beside a full link (%s)" % _buildings.full_link_name(link)
	return ""


# Transmitters from the core out to front [param index], each within relay_step of the last;
# places the first one missing. "" when the chain is complete (or can't be extended now).
func _extend_chain(index: int) -> String:
	if _chain_along(_front_dir(index), _center.distance_to(_front_point(index))):
		return "Transmitter toward the %s front" % _front_name(index)
	return ""


# Network reach out along [param dir] to [param length] from the core: nothing when a building
# there would already link (to a built or planned relay); otherwise one transmitter from the
# relay nearest that point, a link's reach (less relay_margin) toward it. So relays already
# standing are reused however the front point drifts. True if it placed one.
func _chain_along(dir: Vector2, length: float) -> bool:
	var network: Network = _buildings.network
	var target: Vector2 = _center + dir * length
	if network.planned_anchor_at(target) != Network.NONE:
		return false
	var from: Vector2 = network.position_of(network.nearest_planned_relay(target))
	var hop: float = minf(network.link_range - relay_margin, from.distance_to(target))
	var point: Vector2 = from + from.direction_to(target) * hop
	var spare: int = _spare_relay(network.nearest_planned_relay(target))
	if spare != BuildingLayout.NO_BUILDING:
		var spot: Vector2 = _find_spot(point, 6.0, target, INF, Vector2.ZERO, [spare])
		if spot != Vector2.INF:
			_move_to(spare, spot)
			return true
	return _place_near(point, 6.0, BuildingCatalog.TRANSMITTER, target) != Vector2.INF


# Ore miners: turrets against the rim, away from the fronts, each digging the square of rock
# marked ahead of it. One that has dug for miner_seconds moves out along its ray and marks the
# next square. "" when nothing to do.
func _mine() -> String:
	if not caves and _masks != null and _masks.is_ready():
		return _mine_rock()
	for slot: int in _miners():
		if _clock - _miner_since.get(slot, _clock) < miner_seconds:
			continue
		var at: Vector2 = _buildings.layout.position_of(slot)
		var dir: Vector2 = (at - _center).normalized()
		var to: Vector2 = (at + dir * miner_step).floor() + Vector2(0.5, 0.5)
		_miner_since[slot] = _clock # Try again in a while if it can't move now.
		var moving: Array[int] = [slot]
		if to.distance_to(_center) > _hollow + miner_depth or not _open_ground(to, true) \
				or not _buildings.layout.can_place(to, moving):
			continue
		if _buildings.network.planned_anchor_at(to) == Network.NONE:
			if _chain_along(dir, to.distance_to(_center)):
				return "Transmitter for a miner"
			continue
		if not _actions.move([slot], to - at):
			continue
		_changed()
		_mark_ahead(to, dir)
		return "Miner moved out to the %s" % WavePlan.direction_name(dir.angle())
	if _miners().size() >= mini(profile.max_miners, profile.miners_base + floori(float(wave) / maxi(profile.waves_per_miner, 1))):
		return ""
	var kind: int = _dig_kind()
	if not _run_state.can_afford(_buildings.placement_cost(kind)):
		return ""
	var avoid: Array[float] = []
	for index: int in fronts.size():
		avoid.append(_front_dir(index).angle())
	for slot: int in _miners():
		avoid.append((_buildings.layout.position_of(slot) - _center).angle())
	var base: float = _front_dir(0).angle() if not fronts.is_empty() else 0.0
	for i: int in 24:
		# Opposite the first front first, then fanning out both ways.
		var angle: float = base + PI + (ceili(i / 2.0) * (1 if i % 2 == 0 else -1)) * TAU / 24.0
		var far_enough: bool = true
		for other: float in avoid:
			if absf(angle_difference(angle, other)) < deg_to_rad(miner_spacing_degrees):
				far_enough = false
				break
		if not far_enough:
			continue
		var dir: Vector2 = Vector2.from_angle(angle)
		var point: Vector2 = _center + dir * (_hollow - 4.0)
		if _buildings.network.planned_anchor_at(point) == Network.NONE:
			if _chain_along(dir, _hollow - 4.0):
				return "Transmitter for a miner"
			continue
		var placed: Vector2 = _place_near(point, 6.0, kind, _center + dir * (_hollow + 10.0))
		if placed != Vector2.INF:
			_miner_since[_last_slot] = _clock
			_changed()
			_mark_ahead(placed, dir)
			return "Ore miner (%s) at the %s rim" % [BuildingCatalog.NAMES[kind], WavePlan.direction_name(angle)]
	return ""


# Miners off the cave map (surface run 2026-12-22: no rim round the core, so the rim miners
# marked open grass and dug nothing): each stands beside a patch of rock the masks show and digs
# its marked square; once that is mostly gone it moves on to the next patch near it.
func _mine_rock() -> String:
	for slot: int in _miners():
		var at: Vector2 = _buildings.layout.position_of(slot)
		if _clock - _miner_since.get(slot, _clock) < miner_seconds \
				or _rock_in(_miner_mark.get(slot, at)) >= miner_rock_min:
			continue
		_miner_since[slot] = _clock # Try again in a while if it can't move now.
		var next: Vector2 = _rock_spot(at, miner_step * 4.0, slot)
		if next == Vector2.INF:
			continue
		var moving: Array[int] = [slot]
		var to: Vector2 = _find_spot(next, miner_reach, next, INF, Vector2.ZERO, moving)
		if to == Vector2.INF:
			if _chain_along(_center.direction_to(next), _center.distance_to(next)):
				return "Transmitter for a miner"
			continue
		if not _actions.move([slot], to - at):
			continue
		_changed()
		_mark_rock(slot, next)
		return "Miner moved to the rock at (%d, %d)" % [next.x, next.y]
	if _miners().size() >= mini(profile.max_miners, profile.miners_base + floori(float(wave) / maxi(profile.waves_per_miner, 1))):
		return ""
	var kind: int = _dig_kind()
	if not _run_state.can_afford(_buildings.placement_cost(kind)):
		return ""
	var patch: Vector2 = _rock_spot(_center, miner_search, BuildingLayout.NO_BUILDING)
	if patch == Vector2.INF:
		return ""
	var placed: Vector2 = _place_near(patch, miner_reach, kind, patch)
	if placed == Vector2.INF:
		if _chain_along(_center.direction_to(patch), _center.distance_to(patch)):
			return "Transmitter for a miner"
		if _run_state.can_afford(_buildings.placement_cost(BuildingCatalog.TRANSMITTER)):
			# No room or no link there: other patches for a while.
			_rock_failed[patch.snapped(Vector2.ONE * miner_square * 0.5)] = _clock
		return ""
	_miner_since[_last_slot] = _clock
	_changed()
	_mark_rock(_last_slot, patch)
	return "Ore miner (%s) at the rock at (%d, %d)" % [BuildingCatalog.NAMES[kind], patch.x, patch.y]


# The middle of the patch of rock nearest [param from] (within [param radius]) worth a miner:
# rock in its middle and at least miner_rock_min of its samples, not in a front's lane, not
# another miner's square, not given up on lately. Searched in rings outward; INF when none (a
# search from the core that found none is not repeated for drop_retry).
func _rock_spot(from: Vector2, radius: float, miner: int) -> Vector2:
	if from == _center and _clock - _no_rock_at < drop_retry:
		return Vector2.INF
	var cost_start: int = Time.get_ticks_usec()
	var step: float = miner_square * 0.5
	var lanes: Array[Vector2] = []
	for index: int in fronts.size():
		lanes.append(_front_dir(index))
	var ring: float = step
	while ring <= radius:
		var best: Vector2 = Vector2.INF
		var most: int = miner_rock_min - 1
		var count: int = maxi(6, ceili(TAU * ring / step))
		for i: int in count:
			var at: Vector2 = (from + Vector2.from_angle(TAU * i / count) * ring).floor() + Vector2(0.5, 0.5)
			if at.distance_to(_center) <= miner_square \
					or not _masks.has(at, WorldMasks.SOLID) \
					or _clock - _rock_failed.get(at.snapped(Vector2.ONE * step), -INF) < drop_retry:
				continue
			var taken: bool = false
			for other: int in _miner_mark:
				if other != miner and _miner_mark[other].distance_to(at) < miner_square:
					taken = true
					break
			for lane: Vector2 in lanes:
				taken = taken or _in_lane(at, lane)
			if taken:
				continue
			var rock: int = _rock_in(at)
			if rock > most:
				most = rock
				best = at
		if best != Vector2.INF:
			FrameCosts.add(&"bot_rock", cost_start)
			return best
		ring += step
	if from == _center:
		_no_rock_at = _clock
	FrameCosts.add(&"bot_rock", cost_start)
	return Vector2.INF


# Rock pixels among 25 samples (every 3 px) of the miner_square round [param at] (the masks).
func _rock_in(at: Vector2) -> int:
	var rock: int = 0
	for y: int in range(-6, 7, 3):
		for x: int in range(-6, 7, 3):
			if _masks.has(at + Vector2(x, y), WorldMasks.SOLID):
				rock += 1
	return rock


# Marks the miner_square of rock round [param patch] for miner [param slot] to dig.
func _mark_rock(slot: int, patch: Vector2) -> void:
	_miner_mark[slot] = patch
	var half: int = floori(miner_square / 2.0)
	var middle: Vector2i = Vector2i(patch.floor())
	_actions.mark_stone(Rect2i(middle - Vector2i(half, half), Vector2i(miner_square, miner_square)), true)


# Marks the miner_square of rock miner_reach past [param at] along [param dir], for the miner
# there to dig (only stone and ore take a mark; open ground ignores it).
func _mark_ahead(at: Vector2, dir: Vector2) -> void:
	var middle: Vector2i = Vector2i((at + dir * miner_reach).floor())
	var half: int = floori(miner_square / 2.0)
	_actions.mark_stone(Rect2i(middle - Vector2i(half, half), Vector2i(miner_square, miner_square)), true)


# The turret kind that digs for the bot (miners, the digger): the Drill, the best digger, once
# unlocked, else the Riveter.
func _dig_kind() -> int:
	return BuildingCatalog.RAIL if _run_state.is_unlocked(BuildingCatalog.RAIL) else BuildingCatalog.GUN


# The miners still standing (cached for one decision: it is asked for in many loops).
func _miners() -> Array[int]:
	if _miners_valid:
		return _miners_cache
	var list: Array[int] = []
	for slot: int in _miner_since.keys():
		if _buildings.layout.has(slot) and BuildingCatalog.is_turret(_buildings.layout.kind_of(slot)):
			list.append(slot)
		else:
			_miner_since.erase(slot) # Sold or gone (a slot may be reused by another building).
			_miner_mark.erase(slot)
	_miners_cache = list
	_miners_valid = true
	return list


# Miners and a digger still inside the hollow: they dig, they don't man a front.
func _diggers_home() -> int:
	var total: int = 0
	for slot: int in _miners():
		total += 1 if _buildings.layout.position_of(slot).distance_to(_center) <= _hollow + front_radius else 0
	if _buildings.layout.has(_digger) and not _miners().has(_digger) \
			and _buildings.layout.position_of(_digger).distance_to(_center) <= _hollow + front_radius:
		total += 1
	return total


# The closed cave world before any nest has a path to the core: nothing will come until the bot
# digs a way out (on other maps nests are open from the first read).
func _sealed() -> bool:
	return _open_nests == 0 and not _nests.is_empty() and _clock >= dig_after


# Home holds: reach out. In the cave world dig to the next burrow or den (prospecting), elsewhere
# walk an expedition to the nearest nest.
func _reach_out() -> String:
	if not caves:
		return _expedition()
	if not prospect or _run_state.amount_of(ResourceCatalog.RUBBLE) < profile.reserve_rubble + BuildingCatalog.RUBBLE_COSTS[BuildingCatalog.GUN]:
		return ""
	return _dig_to(false)


# Digging out to a burrow or den: mark a corridor of stone from the hollow toward it, then walk
# a turret (the digger: it digs marked rock in range) down it as the rock opens, transmitters
# following behind with its ammo and picking up the rubble.
# [param sealed] (dig out, user 2026-12-17: the bot must open the closed world itself): straight
# to a burrow, nothing is coming yet. Otherwise (prospecting, user 2026-12-17: dens and burrows
# hold the special resources) the corridor halts short of the target, outside a den's wake
# circle; turrets camp there; then it breaks in, and an awake den gets a strike group in range.
# "" when waiting on the rock, on rubble, or with nothing to dig to.
func _dig_to(sealed: bool) -> String:
	var target: Vector2 = _pick_dig_target(sealed)
	if target == Vector2.INF:
		return ""
	var dir: Vector2 = _center.direction_to(target)
	var full: float = _center.distance_to(target)
	var target_name: String = "%s %s" % [WavePlan.direction_name(dir.angle()), "den" if _dig_den else "burrow"]
	if target != _dig_target:
		_dig_target = target
		_digger = BuildingLayout.NO_BUILDING # A digger left on an old corridor stays as a turret.
		_breaking_in = sealed
		_wake_ok = Vector2.INF
		_dig_since = _clock
		_dig_stop = full - (break_in_gap if sealed else (_den_reach if _dig_den else burrow_gap))
		_mark_corridor(dir, _hollow - 6.0, full if sealed else _dig_stop)
		return "Marked a way to the %s" % target_name
	if _clock - _dig_since > dig_patience:
		_dig_skipped[target] = true
		_dig_target = Vector2.INF
		return "Gave up digging to the %s" % target_name
	var walked: String = _walk_digger(dir, target_name)
	if not walked.is_empty() or sealed:
		return walked
	var want: int = profile.strike_base + roundi(profile.strike_per_wave * wave)
	if not _breaking_in:
		if _is_digger(_digger) \
				and (_buildings.layout.position_of(_digger) - _center).dot(dir) < _dig_stop - dig_step:
			return "" # Not at the corridor's end yet.
		# A camp at the corridor's end before breaking in.
		var camp: Vector2 = _center + dir * (_dig_stop - 10.0)
		var camped: int = _count_turrets_near(camp, front_radius)
		if camped < want:
			var kind: int = _next_turret_kind()
			if _place_near(camp, front_radius, kind, target) != Vector2.INF:
				_dig_since = _clock
				return "%s camped on the way to the %s (%d / %d)" % [BuildingCatalog.NAMES[kind], target_name, camped + 1, want]
			if not _run_state.can_afford(_buildings.placement_cost(kind)):
				return "" # Saving up; with no room left the camp is as big as it gets.
		_breaking_in = true
		_wake_ok = target if _dig_den else Vector2.INF
		_mark_corridor(dir, _dig_stop - 6.0, full)
		_dig_stop = full - break_in_gap
		_dig_since = _clock
		return "Breaking in to the %s" % target_name
	# An awake den: turrets in range of it, so it dies while it pours out (empty ones can't be hit).
	if _dig_den and not _dens.has(target):
		var near: int = _count_turrets_near(target, strike_gap + 8.0)
		if near < want:
			var kind: int = _next_turret_kind()
			if _place_near(_center + dir * (full - strike_gap), 8.0, kind, target) != Vector2.INF:
				_dig_since = _clock
				return "%s striking the %s (%d / %d)" % [BuildingCatalog.NAMES[kind], target_name, near + 1, want]
	return ""


# Whether [param slot] is still the digger: a turret standing.
func _is_digger(slot: int) -> bool:
	return _buildings.layout.has(slot) and BuildingCatalog.is_turret(_buildings.layout.kind_of(slot))


# Moves the digger on down the corridor along [param dir], up to _dig_stop: places it at the rim
# first, keeps the chain behind it. "" when waiting on the rock, rubble, or there already.
func _walk_digger(dir: Vector2, target_name: String) -> String:
	if not _is_digger(_digger):
		_digger = BuildingLayout.NO_BUILDING
		var start: Vector2 = _center + dir * (_hollow - 4.0)
		if _buildings.network.planned_anchor_at(start) == Network.NONE:
			return "Transmitter for the digger" if _chain_along(dir, _hollow - 4.0) else ""
		var kind: int = _dig_kind()
		if _place_near(start, 6.0, kind, start + dir * 10.0) == Vector2.INF:
			return ""
		_digger = _last_slot
		return "Digger (%s) at the rim toward the %s" % [BuildingCatalog.NAMES[kind], target_name]
	var at: Vector2 = _buildings.layout.position_of(_digger)
	var along: float = (at - _center).dot(dir)
	if along >= _dig_stop - 0.5:
		return ""
	var to: Vector2 = (_center + dir * minf(along + dig_step, _dig_stop)).floor() + Vector2(0.5, 0.5)
	var moving: Array[int] = [_digger]
	if not _open_ground(to, true) or not _buildings.layout.can_place(to, moving) or _wakes_den(to):
		return "" # The rock there isn't cut yet.
	if _buildings.network.planned_anchor_at(to) == Network.NONE:
		return "Transmitter behind the digger" if _relay_behind(dir, along) else ""
	if not _actions.move(moving, to - at):
		return ""
	_changed()
	_last_placed = to
	_flash = 1.0
	_dig_since = _clock
	return "Digger on toward the %s (%d px to go)" % [target_name, roundi(_dig_stop - (to - _center).dot(dir))]


# What to dig toward: sealed burrows ([param sealed]: only those, to open the world), else also
# sleeping dens; the nearest whose straight line from the core stays clear of other sleeping
# dens (digging past one would wake it), the nearest at all when none does. Once picked it stays
# while it is still worth it (a burrow still sealed, a den not yet empty), so the corridor isn't
# marked twice. Sets _dig_den. Vector2.INF when there's nothing left.
func _pick_dig_target(sealed: bool) -> Vector2:
	var burrows: Array[Vector2] = []
	for slot: int in _nests:
		if not _open_slots.has(slot):
			burrows.append(_nests[slot])
	var dens: Array[Vector2] = []
	if not sealed and prospect:
		dens = _standing_dens
	if _dig_target != Vector2.INF and not _dig_skipped.has(_dig_target) \
			and ((_dig_den and dens.has(_dig_target)) or (not _dig_den and burrows.has(_dig_target))):
		return _dig_target
	var best: Vector2 = Vector2.INF
	var best_clear: bool = false
	var best_den: bool = false
	for den_kind: bool in [false, true]:
		for at: Vector2 in (dens if den_kind else burrows):
			# A den already awake isn't a new target: the camp that woke it fights it.
			if _dig_skipped.has(at) or (den_kind and not _dens.has(at)):
				continue
			var clear: bool = true
			for den: Vector2 in _dens:
				if den != at and Geometry2D.get_closest_point_to_segment(den, _center, at).distance_to(den) <= _den_reach + dig_width:
					clear = false
					break
			if (clear and not best_clear) or (clear == best_clear and at.distance_to(_center) < best.distance_to(_center)):
				best = at
				best_clear = clear
				best_den = den_kind
	_dig_den = best_den
	return best


# Marks the stone in a dig_width corridor along [param dir] from [param from] to [param to] px
# out from the core, for cutting.
func _mark_corridor(dir: Vector2, from: float, to: float) -> void:
	var half: int = floori(dig_width / 2.0)
	var t: float = from
	var end: float = to
	while t <= end:
		var cell: Vector2i = Vector2i((_center + dir * t).floor())
		_actions.mark_stone(Rect2i(cell - Vector2i(half, half), Vector2i(dig_width, dig_width)), true)
		t += maxf(dig_width * 0.5, 1.0)


# A transmitter on the corridor behind the digger (standing at [param along] down [param dir]):
# the furthest open spot in reach of the chain, a body's length back. True if it placed one.
func _relay_behind(dir: Vector2, along: float) -> bool:
	var t: float = along - (BuildingLayout.BODY + 1)
	while t > _hollow - 8.0:
		var at: Vector2 = (_center + dir * t).floor() + Vector2(0.5, 0.5)
		if _can_place(at) and _actions.build(at, BuildingCatalog.TRANSMITTER) != BuildingLayout.NO_BUILDING:
			_changed()
			_last_placed = at
			_flash = 1.0
			return true
		t -= 1.0
	return _chain_along(dir, along)


# Turrets round the core for diggers and flyers (they come straight, from any side): each goes
# where the ring is thinnest, the side of the nearest nest (or the first front) first on a tie.
func _air_defense() -> String:
	if wave < profile.air_from_wave:
		return ""
	var have: int = _air_turrets()
	if have >= profile.air_base + roundi(profile.air_per_wave * (wave - profile.air_from_wave + 1)):
		return ""
	var toward: Vector2 = _target_nest()
	if toward == Vector2.INF:
		toward = _center + _front_dir(0) * 100.0
	var dir: Vector2 = (toward - _center).normalized()
	var kind: int = BuildingCatalog.GUN
	if _run_state.is_unlocked(BuildingCatalog.PULSE) and have > 0 \
			and float(_count_near(_center, air_radius + 8.0, BuildingCatalog.PULSE)) < have * profile.air_pulse_share:
		kind = BuildingCatalog.PULSE
	# Twelve spots round the core, nearest the nest first; the thinnest one free gets it.
	var tried: Array[Vector2] = []
	for i: int in 12:
		var turn: int = ceili(i / 2.0) * (1 if i % 2 == 1 else -1)
		tried.append(_center + dir.rotated(turn * TAU / 12.0) * air_radius)
	var rank: Dictionary[Vector2, int] = {} # Turrets near it, then nest side first (sorting isn't stable).
	for i: int in tried.size():
		rank[tried[i]] = _count_turrets_near(tried[i], 7.0) * tried.size() + i
	tried.sort_custom(func(a: Vector2, b: Vector2) -> bool: return rank[a] < rank[b])
	for around: Vector2 in tried:
		if _place_near(around, 6.0, kind, around) != Vector2.INF:
			return "%s guarding the core (%d)" % [BuildingCatalog.NAMES[kind], have + 1]
	return ""


func _air_turrets() -> int:
	return _count_turrets_near(_center, air_radius + 8.0)


# Turrets out past the rim (expedition escorts and strike groups), not counted at the fronts.
func _away_turrets() -> int:
	return _count_turrets() - _count_turrets_near(_center, _hollow + front_radius)


# The nest nearest the core, or Vector2.INF.
func _target_nest() -> Vector2:
	var best: Vector2 = Vector2.INF
	for slot: int in _nests:
		if _nests[slot].distance_to(_center) < best.distance_to(_center):
			best = _nests[slot]
	return best


# Whether [param at] lies along one of its miners' rays (in or toward the pocket it cuts).
func _in_pocket(at: Vector2) -> bool:
	var angle: float = (at - _center).angle()
	for slot: int in _miners():
		if absf(angle_difference(angle, (_buildings.layout.position_of(slot) - _center).angle())) < deg_to_rad(miner_pocket_degrees):
			return true
	return false


# Where the expedition grows from: the relay nearest [param target] among those out past the
# rim (not in a miner's pocket, a dead end: 2026-12-15 runs got stuck there all game); with
# none out yet, the relay nearest the mouth of the front facing the target.
func _expedition_tip(target: Vector2) -> Vector2:
	var best: Vector2 = Vector2.INF
	var mouth: Vector2 = _mouth_toward(target)
	var nearest_mouth: Vector2 = _center
	for slot: int in _slots_of(BuildingCatalog.TRANSMITTER):
		var at: Vector2 = _buildings.layout.position_of(slot)
		if at.distance_to(_center) > _hollow + 4.0 and at.distance_to(target) < best.distance_to(target) \
				and not _in_pocket(at):
			best = at
		if at.distance_to(mouth) < nearest_mouth.distance_to(mouth):
			nearest_mouth = at
	return best if best != Vector2.INF else nearest_mouth


func _mouth_toward(target: Vector2) -> Vector2:
	return _center + _front_dir(_front_toward(target)) * (_hollow + opening_depth * 3.0)


# Out toward the nearest nest: guard the chain's tip, grow it, and once in reach, build a
# strike group. "" when nothing to do.
func _expedition() -> String:
	var target: Vector2 = _target_nest()
	if target == Vector2.INF or _sealed(): # Sealed: the digger opens the way (its relays would block it).
		return ""
	# Only rubble above the reserve: the fronts come first.
	if _run_state.amount_of(ResourceCatalog.RUBBLE) < profile.reserve_rubble + BuildingCatalog.RUBBLE_COSTS[BuildingCatalog.GUN]:
		return ""
	var tip: Vector2 = _expedition_tip(target)
	var nest_name: String = WavePlan.direction_name((target - _center).angle())
	if tip.distance_to(target) <= strike_distance:
		var near: int = _count_turrets_near(target, strike_distance + front_radius)
		if near < profile.strike_base + roundi(profile.strike_per_wave * wave):
			var kind: int = _next_turret_kind()
			if _place_near(tip, front_radius, kind, target) != Vector2.INF:
				return "%s striking the %s nest (%d)" % [BuildingCatalog.NAMES[kind], nest_name, near + 1]
		return ""
	# Guard the tip once it is past the rim: enemies walk down the tunnel through it.
	# (A guard that can't be placed doesn't hold the chain up.)
	if tip.distance_to(_center) > _hollow + 4.0 and _count_turrets_near(tip, 10.0) < profile.escorts_per_relay:
		if _place_near(tip, 10.0, BuildingCatalog.GUN, target, INF, _front_dir(_front_toward(target))) != Vector2.INF:
			return "Gun guarding the way to the %s nest" % nest_name
	var next: Vector2 = _next_relay_spot(tip, target)
	if next == Vector2.INF:
		expedition_note = "stuck at (%d, %d): no open ground a hop on" % [roundi(tip.x), roundi(tip.y)]
		return ""
	if _actions.build(next, BuildingCatalog.TRANSMITTER) == BuildingLayout.NO_BUILDING:
		return ""
	expedition_note = ""
	_changed()
	_last_placed = next
	_flash = 1.0
	return "Transmitter toward the %s nest (%d px to go)" % [nest_name, roundi(next.distance_to(target))]


## Where the expedition's next relay goes from [param tip]: the placeable spot (open ground in
## sight all round, in reach) within relay_step that brings it closest to [param target]; if
## none gets min_progress closer (a tunnel leading away), the one furthest from the core with
## the tip outside the hollow, or the one nearest a front's mouth inside it. Vector2.INF if none.
func _next_relay_spot(tip: Vector2, target: Vector2) -> Vector2:
	if not _run_state.can_afford(_buildings.placement_cost(BuildingCatalog.TRANSMITTER)):
		return Vector2.INF
	var cost_start: int = Time.get_ticks_usec()
	var closer: Vector2 = Vector2.INF
	var outward: Vector2 = Vector2.INF
	var step: float = 2.0
	var cells: int = ceili(relay_step / step)
	var inside: bool = tip.distance_to(_center) <= _hollow + 4.0
	var mouth: Vector2 = _mouth_toward(target)
	for y: int in range(-cells, cells + 1):
		for x: int in range(-cells, cells + 1):
			var at: Vector2 = (tip + Vector2(x, y) * step).floor() + Vector2(0.5, 0.5)
			if at.distance_to(tip) > relay_step or at.distance_to(tip) < relay_step * min_hop:
				continue
			if not _can_place(at) or not _open_ground(at, true):
				continue
			if tip.distance_to(target) - at.distance_to(target) >= min_progress \
					and (closer == Vector2.INF or at.distance_to(target) < closer.distance_to(target)):
				closer = at
			var better_out: bool = (at.distance_to(mouth) < outward.distance_to(mouth) and at.distance_to(mouth) <= tip.distance_to(mouth) - min_progress) if inside \
				else at.distance_to(_center) > (outward.distance_to(_center) if outward != Vector2.INF else tip.distance_to(_center) + min_progress)
			if better_out:
				outward = at
	FrameCosts.add(&"bot_spots", cost_start)
	# Inside the hollow only the way out through a front counts (straight at the nest is rock).
	if inside:
		return outward
	return closer if closer != Vector2.INF else outward


# The front whose direction is nearest the direction of [param target].
func _front_toward(target: Vector2) -> int:
	var angle: float = (target - _center).angle()
	var best: int = 0
	for index: int in fronts.size():
		if absf(angle_difference(_front_dir(index).angle(), angle)) < absf(angle_difference(_front_dir(best).angle(), angle)):
			best = index
	return best


func _count_turrets_near(at: Vector2, radius: float) -> int:
	_census()
	var total: int = 0
	var reach: float = radius * radius
	for turret: Vector2 in _turret_at:
		if turret.distance_squared_to(at) <= reach:
			total += 1
	return total


func _count_near(at: Vector2, radius: float, kind: int) -> int:
	var total: int = 0
	for slot: int in _slots_of(kind):
		if _buildings.layout.position_of(slot).distance_to(at) <= radius:
			total += 1
	return total


# Open ground for a building's body at [param at]: no rock under it in the terrain picture,
# seen or not (user, 2026-12-15: buildings may go into fog). Without a terrain picture (tests),
# ground in sight as before: its middle, or with [param area] its whole body.
func _open_ground(at: Vector2, area: bool = false) -> bool:
	if _masks == null or not _masks.is_ready():
		return _seen_area(at) if area else _seen(at)
	return not _masks.has(at, WorldMasks.BODY_ON_ROCK)


# Whether a building at [param at] would wake a sleeping den.
func _wakes_den(at: Vector2) -> bool:
	for den: Vector2 in _dens:
		if den != _wake_ok and den.distance_to(at) <= _den_reach:
			return true
	return false


## Hands down the world masks (main keeps them current from GpuWorld.masks_read).
func set_masks(masks: WorldMasks) -> void:
	_masks = masks


# Open ground in sight round [param at] (a building's body), not a rock face at sight's edge.
func _seen_area(at: Vector2) -> bool:
	for offset: Vector2 in [Vector2.ZERO, Vector2(-3, -3), Vector2(3, -3), Vector2(-3, 3), Vector2(3, 3)]:
		if not _seen(at + offset):
			return false
	return true


# Front turrets fill the area round the hot spot (growing each wave), nearest its far side from
# the core first (toward the enemy); past the rim only along a tunnel's walls, keeping its
# middle lane open.
func _place_turret(front: int, kind: int) -> bool:
	var toward: Vector2 = _front_point(front) + _front_dir(front) * front_push
	var radius: float = minf(front_radius + profile.front_growth * wave, profile.front_radius_max)
	return _place_near(_front_point(front), radius, kind, toward, INF, _front_dir(front)) != Vector2.INF


# Buys a [param kind] blueprint at the placeable spot within [param radius] of [param around]
# (and [param max_from_core] of the core; outside [param lane]'s open middle when given) that is
# closest to [param toward]: on free open ground, in reach of a (planned) relay, affordable. Returns where, or Vector2.INF.
func _place_near(around: Vector2, radius: float, kind: int, toward: Vector2, max_from_core: float = INF,
		lane: Vector2 = Vector2.ZERO) -> Vector2:
	if not _run_state.can_afford(_buildings.placement_cost(kind)):
		return Vector2.INF
	var best: Vector2 = _find_spot(around, radius, toward, max_from_core, lane)
	if best == Vector2.INF:
		return Vector2.INF
	var slot: int = _actions.build(best, kind)
	if slot == BuildingLayout.NO_BUILDING:
		return Vector2.INF
	_changed()
	_last_slot = slot
	_last_placed = best
	_flash = 1.0
	return best


# The spot within [param radius] of [param around] nearest [param toward] where a building
# can stand, on open ground and linked; [param moving] lists buildings that will leave their place
# (they neither block the spot nor count as its link). INF when there is none.
# Walks grid offsets outward from [param toward] and stops at the first fit, so a front with
# room costs a few checks; the cheapest checks go first (the spacing and rock masks are a byte
# each). A search that found no room is remembered (see spot_retry).
func _find_spot(around: Vector2, radius: float, toward: Vector2, max_from_core: float = INF,
		lane: Vector2 = Vector2.ZERO, moving: Array[int] = []) -> Vector2:
	var cost_start: int = Time.get_ticks_usec()
	var key: String = ""
	if moving.is_empty():
		key = "%d,%d,%d,%d,%d,%d,%.2f,%.2f" % [roundi(around.x), roundi(around.y), roundi(radius), roundi(toward.x),
			roundi(toward.y), roundi(minf(max_from_core, 99999.0)), lane.x, lane.y]
		if _no_room.has(key):
			var seen: Vector3 = _no_room[key]
			if _clock - seen.x < spot_retry and int(seen.y) == _buildings.layout.freed \
					and int(seen.z) == _slots_of(BuildingCatalog.TRANSMITTER).size():
				FrameCosts.add(&"bot_spots", cost_start)
				return Vector2.INF
			_no_room.erase(key)
	var best: Vector2 = Vector2.INF
	var apart: float = around.distance_to(toward)
	if apart + radius + SPOT_STEP <= SPOT_REACH:
		# Nearest first: only offsets whose length could land in [param around]'s disk.
		_make_offsets()
		var first: int = _offset_lengths.bsearch(maxf(apart - radius - SPOT_STEP, 0.0))
		var last: float = apart + radius + SPOT_STEP
		for index: int in range(first, _offsets.size()):
			if _offset_lengths[index] > last:
				break
			var at: Vector2 = (toward + _offsets[index]).floor() + Vector2(0.5, 0.5)
			if at.distance_to(around) <= radius and _spot_fits(at, max_from_core, lane, moving):
				best = at
				break
	else:
		# [param toward] far off (an expedition guard facing a nest): scan the small disk.
		var best_distance: float = INF
		var cells: int = ceili(radius / SPOT_STEP)
		for y: int in range(-cells, cells + 1):
			for x: int in range(-cells, cells + 1):
				var at: Vector2 = (around + Vector2(x, y) * SPOT_STEP).floor() + Vector2(0.5, 0.5)
				if at.distance_to(around) > radius:
					continue
				var distance: float = at.distance_to(toward)
				if distance < best_distance and _spot_fits(at, max_from_core, lane, moving):
					best = at
					best_distance = distance
	if best == Vector2.INF and not key.is_empty():
		_no_room[key] = Vector3(_clock, _buildings.layout.freed, _slots_of(BuildingCatalog.TRANSMITTER).size())
	FrameCosts.add(&"bot_spots", cost_start)
	return best


# Whether a building could go at [param at] (see _find_spot), cheapest checks first.
func _spot_fits(at: Vector2, max_from_core: float, lane: Vector2, moving: Array[int]) -> bool:
	if at.distance_to(_center) > max_from_core or (lane != Vector2.ZERO and _in_lane(at, lane)):
		return false
	if moving.is_empty():
		return _can_place(at)
	return _buildings.layout.can_place(at, moving) and _open_ground(at) and not _wakes_den(at) \
		and not (_buildings.network.planned_anchor_at(at) in [Network.NONE] + moving)


static func _make_offsets() -> void:
	if not _offsets.is_empty():
		return
	var list: Array[Vector2] = []
	var cells: int = ceili(SPOT_REACH / SPOT_STEP)
	for y: int in range(-cells, cells + 1):
		for x: int in range(-cells, cells + 1):
			var offset: Vector2 = Vector2(x, y) * SPOT_STEP
			if offset.length() <= SPOT_REACH:
				list.append(offset)
	list.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.length_squared() < b.length_squared())
	for offset: Vector2 in list:
		_offsets.append(offset)
		_offset_lengths.append(offset.length())


# Where a new generator goes: behind the neediest far front's turrets (its packets then serve
# that front first, off the core's trunk), else by the core away from the first front.
func _generator_spot() -> Vector2:
	var home: Vector2 = _center - _front_dir(0) * 14.0
	if fronts.is_empty() or _generators_near(_center, generator_front_distance) < home_generators:
		return home
	var front: int = _neediest_front()
	if _center.distance_to(_front_point(front)) < generator_front_distance:
		return home
	return _front_point(front) - _front_dir(front) * 14.0


func _generators_near(at: Vector2, radius: float) -> int:
	return _count_near(at, radius, BuildingCatalog.GENERATOR)


# One generator beyond home_generators by the core moves out behind a far front. "" if none.
func _move_generator_out() -> String:
	if fronts.is_empty() or _generators_near(_center, generator_front_distance) <= home_generators:
		return ""
	var front: int = _neediest_front()
	if _center.distance_to(_front_point(front)) < generator_front_distance:
		return ""
	for slot: int in _slots_of(BuildingCatalog.GENERATOR):
		if not _can_move(slot) or _buildings.layout.position_of(slot).distance_to(_center) > generator_front_distance:
			continue
		var target: Vector2 = _front_point(front) - _front_dir(front) * 14.0
		var spot: Vector2 = _find_spot(target, 22.0, target, INF, Vector2.ZERO, [slot])
		_moved_at[slot] = _clock
		if spot == Vector2.INF:
			return ""
		_move_to(slot, spot)
		return "Generator moved out to the %s front" % _front_name(front)
	return ""


# Moves [param slot] to [param to] (free) and marks it as just moved.
func _move_to(slot: int, to: Vector2) -> void:
	if not _actions.move([slot], to - _buildings.layout.position_of(slot)):
		return
	_changed()
	_moved_at[slot] = _clock
	_last_placed = to
	_flash = 1.0


func _can_move(slot: int) -> bool:
	return _clock - _moved_at.get(slot, -INF) >= move_cooldown


# A transmitter that carries nothing (no building or relay links through it), may move, isn't
# [param keep] and isn't the expedition's tip; NO_BUILDING when there is none.
func _spare_relay(keep: int) -> int:
	var tip: Vector2 = _expedition_tip(_target_nest()) if not _nests.is_empty() else Vector2.INF
	for slot: int in _slots_of(BuildingCatalog.TRANSMITTER):
		if slot != keep and _buildings.network.carries_nothing(slot) and _can_move(slot) \
				and _buildings.layout.position_of(slot) != tip:
			return slot
	return BuildingLayout.NO_BUILDING


# The richest drops cells (loose rubble and ore on the ground) the bot could cover now, at
# most drop_tries, richest first: out past the core's pickup, out of every (planned)
# transmitter's pickup (its link range), near enough for a new transmitter to link and still
# reach them, and not failed in the last drop_retry seconds. (Run 15: the richest pile sat in a
# map corner far off the network, the bot tried it every think and never covered anything else.)
func _drop_targets() -> Array[Vector2]:
	var cost_start: int = Time.get_ticks_usec()
	var targets: Array[Vector2] = []
	if drops == null:
		return targets
	var network: Network = _buildings.network
	var units: Dictionary[Vector2, float] = {}
	var cells: Dictionary[Rect2, float] = drops.warm_cells(drop_min_units)
	for cell: Rect2 in cells:
		var middle: Vector2 = cell.get_center()
		if middle.distance_to(_center) <= _hollow or _clock - _drop_failed.get(middle, -INF) < drop_retry:
			continue
		# The nearest relay already picks it up, or is too far for one more to link and reach it.
		var relay: Vector2 = network.position_of(network.nearest_planned_relay(middle))
		if relay.distance_to(middle) <= network.link_range or relay.distance_to(middle) > network.link_range * 2.0 - 2.0:
			continue
		units[middle] = cells[cell]
		targets.append(middle)
	targets.sort_custom(func(a: Vector2, b: Vector2) -> bool: return units[a] > units[b])
	FrameCosts.add(&"bot_drops", cost_start)
	return targets.slice(0, drop_tries)


func _nearest_front(at: Vector2) -> int:
	var best: int = 0
	for index: int in fronts.size():
		if _front_point(index).distance_to(at) < _front_point(best).distance_to(at):
			best = index
	return best


# Whether [param at] is past the rim inside the open lane down the middle of the front going
# [param dir] (a building's half body counts).
func _in_lane(at: Vector2, dir: Vector2) -> bool:
	var offset: Vector2 = at - _center
	return offset.dot(dir) > _hollow - 2.0 and absf(offset.cross(dir)) < open_lane * 0.5 + 3.0


func _can_place(at: Vector2) -> bool:
	return _buildings.layout.can_place(at) and _open_ground(at) and not _wakes_den(at) \
		and _buildings.network.planned_anchor_at(at) != Network.NONE


# The front with the fewest turrets near it.
func _neediest_front() -> int:
	var best: int = 0
	var fewest: int = 1 << 30
	for index: int in fronts.size():
		var near: int = _count_turrets_near(_front_point(index), front_radius + 6.0)
		if near < fewest:
			fewest = near
			best = index
	return best


# The unlocked turret kind furthest below its share of the profile.mix.
func _next_turret_kind() -> int:
	var total: int = _count_turrets()
	var best: int = BuildingCatalog.GUN
	var best_gap: float = -INF
	for kind: int in BuildingCatalog.TURRET_KINDS:
		if kind >= profile.mix.size() or profile.mix[kind] <= 0.0 or not _run_state.is_unlocked(kind):
			continue
		var gap: float = profile.mix[kind] * (total + 1) - _count(kind)
		if gap > best_gap:
			best_gap = gap
			best = kind
	return best


# Upgrades (user, 2026-12-15: it stopped buying once its lists ran out). In order: Core repair
# whenever essence allows, ore tracks in
# ore_plan() order, then any other ore track, cheapest first; storage for rubble or ore near its
# cap (income past the cap is lost; ore is spent first if it can be); rubble tracks (only when [param idle], nothing to
# build, unless the profile puts upgrades first, and keeping the reserve) in RUBBLE_PLAN
# order, then any other, cheapest first. The cheapest-first fallback covers every track in
# UpgradeCatalog, so tracks added later get bought too. Returns what it bought.
func _buy_upgrades(idle: bool) -> String:
	if _run_state.can_buy_upgrade(UpgradeCatalog.CORE_REPAIR) and _actions.buy_upgrade(UpgradeCatalog.CORE_REPAIR):
		return "Bought %s" % _upgrade_name(UpgradeCatalog.CORE_REPAIR) # Essence has no other use.
	var ore_tracks: Array[int] = ore_plan()
	ore_tracks.append(_cheapest_upgrade(ResourceCatalog.ORE, 0))
	for track: int in ore_tracks:
		if track >= 0 and _run_state.can_buy_upgrade(track) and _actions.buy_upgrade(track):
			return "Bought %s" % _upgrade_name(track)
	for resource: int in ResourceCatalog.count():
		if resource == ResourceCatalog.POWER:
			continue # The pool sits full whenever nothing is wanted: that loses nothing.
		var storage: int = UpgradeCatalog.storage_track(resource)
		if storage >= 0 and _run_state.amount_of(resource) >= _run_state.capacity_of(resource) * storage_at \
				and _run_state.can_buy_upgrade(storage) and _actions.buy_upgrade(storage):
			return "Bought %s" % _upgrade_name(storage)
	if _saving or (not idle and not profile.upgrades_first):
		return ""
	var rubble_tracks: Array[int] = RUBBLE_PLAN.duplicate()
	rubble_tracks.append(_cheapest_upgrade(ResourceCatalog.RUBBLE, profile.reserve_rubble))
	var rubble: int = _run_state.amount_of(ResourceCatalog.RUBBLE)
	for track: int in rubble_tracks:
		if track >= 0 and _run_state.can_buy_upgrade(track) and rubble - _run_state.upgrade_cost(track) >= profile.reserve_rubble:
			_actions.buy_upgrade(track)
			return "Bought %s" % _upgrade_name(track)
	return ""


## The cheapest upgrade bought with [param currency] that it can buy now and still keep
## [param reserve]: any track in UpgradeCatalog but storage (bought by the cap rule), or -1.
func _cheapest_upgrade(currency: int, reserve: int) -> int:
	var best: int = -1
	for track: int in UpgradeCatalog.count():
		if UpgradeCatalog.currency(track) != currency or UpgradeCatalog.is_storage(track) \
				or not _run_state.can_buy_upgrade(track):
			continue
		var cost: int = _run_state.upgrade_cost(track)
		if _run_state.amount_of(currency) - cost >= reserve and (best < 0 or cost < _run_state.upgrade_cost(best)):
			best = track
	return best


## Ore upgrades in the order the bot wants them: the railgun, mortar, pulse and flame unlocks,
## then damage and fire rate for each, then range (each bought as soon as it is affordable).
static func ore_plan() -> Array[int]:
	var plan: Array[int] = [UpgradeCatalog.unlock_track(BuildingCatalog.RAIL), UpgradeCatalog.unlock_track(BuildingCatalog.MORTAR),
		UpgradeCatalog.unlock_track(BuildingCatalog.PULSE), UpgradeCatalog.unlock_track(BuildingCatalog.FLAME)]
	for stat: UpgradeCatalog.Stat in [UpgradeCatalog.Stat.DAMAGE, UpgradeCatalog.Stat.FIRE_RATE, UpgradeCatalog.Stat.RANGE]:
		for kind: int in [BuildingCatalog.GUN, BuildingCatalog.RAIL, BuildingCatalog.MORTAR, BuildingCatalog.FLAME]:
			plan.append(UpgradeCatalog.combat_track(kind, stat))
	return plan


static func _upgrade_name(track: int) -> String:
	var kind: int = UpgradeCatalog.kind_of(track)
	if kind >= 0 and UpgradeCatalog.is_unlock(track):
		return "%s unlock" % BuildingCatalog.NAMES[kind]
	return UpgradeCatalog.NAMES[track]


static func _seen_in(vis: PackedByteArray, size: int, at: Vector2) -> bool:
	var cell: Vector2i = Vector2i(at.floor())
	if cell.x < 0 or cell.y < 0 or cell.x >= size or cell.y >= size:
		return false
	var index: int = (cell.y * size + cell.x) * 4
	return index < vis.size() and (vis[index] & 1) != 0


func _seen(at: Vector2) -> bool:
	return _seen_in(_visibility, _world_size, at)


# From the core toward front [param index]; a front on the core itself faces the nearest nest.
func _front_dir(index: int) -> Vector2:
	if index < fronts.size() and fronts[index].distance_to(_center) > 2.0:
		return (fronts[index] - _center).normalized()
	var nest: Vector2 = _target_nest()
	return (nest - _center).normalized() if nest != Vector2.INF else Vector2.RIGHT


func _front_point(index: int) -> Vector2:
	return fronts[index] if index < fronts.size() else _center


func _front_name(index: int) -> String:
	return WavePlan.direction_name(_front_dir(index).angle())


func _count(kind: int) -> int:
	return _slots_of(kind).size()


func _count_turrets() -> int:
	_census()
	return _turret_at.size()


# Slots of [param kind] (from this decision's census).
func _slots_of(kind: int) -> Array:
	_census()
	return _kind_slots[kind] if kind < _kind_slots.size() else []


# Counts the buildings once (see _census_valid); _changed() makes the next ask count again.
func _census() -> void:
	if _census_valid:
		return
	_census_valid = true
	_kind_slots.clear()
	for kind: int in BuildingCatalog.NAMES.size():
		_kind_slots.append([])
	_turret_at.clear()
	var layout: BuildingLayout = _buildings.layout
	for slot: int in layout.slots():
		var kind: int = layout.kind_of(slot)
		_kind_slots[kind].append(slot)
		if BuildingCatalog.is_turret(kind):
			_turret_at.append(layout.position_of(slot))


# The bot placed, moved or switched a building: count again when next asked.
func _changed() -> void:
	_census_valid = false
	_miners_valid = false


func _say(text: String) -> void:
	if text == _status:
		return
	_status = text
	var line: String = text if text.is_empty() else "Bot: %s" % text
	if status_label != null:
		status_label.text = line
	status_changed.emit(line)


# The activity map's warm cells, its fronts (a line from the core to each hot spot and the
# area its turrets fill) and a ring where it last built.
func _draw() -> void:
	if not active:
		return
	# The activity map as it sees it: from a faint pale orange where a few enemies were hit to a
	# deep, nearly opaque red at the hottest front (user, 2026-12-15: the old 6-28% range hid
	# the difference).
	if activity != null:
		var hottest: float = maxf(activity.max_heat(), 1.0)
		var cells: Dictionary[Rect2, float] = activity.warm_cells(front_min_heat * 0.2)
		for rect: Rect2 in cells:
			var t: float = minf(cells[rect] / hottest, 1.0)
			draw_rect(rect, Color(HEAT_COOL.lerp(HEAT_HOT, t), lerpf(0.06, 0.8, t)))
	# The drops map: piles out past the core's pickup, outlined in rubble brown.
	if drops != null:
		var richest: float = maxf(drops.max_heat(), 1.0)
		var piles: Dictionary[Rect2, float] = drops.warm_cells(drop_min_units)
		for rect: Rect2 in piles:
			draw_rect(rect.grow(-1.0), Color(0.85, 0.62, 0.3, 0.3 + 0.5 * minf(piles[rect] / richest, 1.0)), false, -1.0)
	var color: Color = Color(0.5, 0.9, 1.0, 0.5)
	for index: int in fronts.size():
		var point: Vector2 = _front_point(index)
		draw_dashed_line(_center, point, color, -1.0, 2.0)
		draw_arc(point, front_radius, 0.0, TAU, 48, Color(color, 0.25), -1.0)
		draw_circle(point, 1.0, color)
	var target: Vector2 = _target_nest()
	if target != Vector2.INF and wave >= profile.expedition_from_wave:
		var tip: Vector2 = _expedition_tip(target)
		draw_dashed_line(tip, target, Color(1.0, 0.6, 0.9, 0.5), -1.0, 3.0)
		draw_arc(target, strike_distance, 0.0, TAU, 48, Color(1.0, 0.6, 0.9, 0.3), -1.0)
	if _flash > 0.0 and _last_placed != Vector2.INF:
		draw_arc(_last_placed, 3.0 + (1.0 - _flash) * 4.0, 0.0, TAU, 24, Color(1.0, 1.0, 1.0, _flash), -1.0)
