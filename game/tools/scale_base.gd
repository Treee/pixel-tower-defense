class_name ScaleBase
extends Node2D
## A packed base of [member building_count] buildings to look at by hand (issue #13; run it with
## F6): the real game on a blank 2048² map, without waves. Once it stands, a turret in view is
## wrecked every [member wreck_every] seconds with no rubble to rebuild it, and the label says
## how long the alert took to show. Then the rubble arrives and it is rebuilt.
## The numbers version, with fights: test/scenarios/bench_scale_scenarios.gd.

const MAIN_SCENE: PackedScene = preload("res://game/main.tscn")
## Loaded when the scene runs: exported builds leave the test folder out.
const BLANK_TERRAIN: String = "res://test/scenarios/blank_terrain.tres"
## Buildings stand on a square grid this far apart (Buildings.spacing).
const STEP: float = 6.0
## A transmitter on every RELAY_EVERY-th grid line both ways, a generator every GENERATOR_EVERY-th spot.
const RELAY_EVERY: int = 4
const GENERATOR_EVERY: int = 9
const TURRETS: Array[int] = [BuildingCatalog.GUN, BuildingCatalog.RAIL, BuildingCatalog.MORTAR, BuildingCatalog.PULSE]
## The alert strip's id for wrecked buildings (AlertBoard: one alert per Buildings.Problem).
const RUIN_ALERT: StringName = &"problem_0"

@export var building_count: int = 100000
@export var world_size: int = 2048
## Buildings placed per frame while the base goes up.
@export var placed_per_frame: int = 1500
## Seconds from a rebuilt turret to the next wreck.
@export var wreck_every: float = 8.0
## Seconds a wreck stays before its rubble arrives.
@export var wreck_stays: float = 8.0
## The camera's zoom limit here (main.tscn's stops well before the whole base fits).
@export var min_zoom: float = 0.3

var _main: Main

@onready var _status: Label = %Status


func _ready() -> void:
	MapSetup.clear()
	MapSetup.terrain = load(BLANK_TERRAIN) as TerrainSettings
	MapSetup.hollow = world_size * 0.75 # Past the corners: the whole map is cleared ground.
	_main = MAIN_SCENE.instantiate() as Main
	(_main.get_node("GpuWorld") as GpuWorld).world_size = world_size
	var dens: DenDirector = _main.get_node("DenDirector") as DenDirector
	dens.min_dens = 0
	dens.max_dens = 0
	_main.min_zoom = min_zoom
	add_child(_main)
	MapSetup.clear()
	_main.wave_director.set_sandbox(true)
	_main.run_state.unlock_all()
	_main.set_time(false, 1.0)
	_run()


func _run() -> void:
	_status.text = "Making the map..."
	while not _main.masks.is_ready():
		await get_tree().process_frame
	await _fill()
	while true:
		_status.text = "%d buildings. The next turret is wrecked in a few seconds." % _main.buildings.layout.count()
		await get_tree().create_timer(wreck_every).timeout
		await _wreck_one()


# Puts the base up from the core outwards: transmitters first, then the rest with full magazines.
func _fill() -> void:
	var half: int = ceili(sqrt(building_count * 1.05 + 200.0) * 0.5)
	var relays: Array[Vector2] = []
	var others: Array[Vector2] = []
	for y: int in range(-half, half + 1):
		for x: int in range(-half, half + 1):
			var spots: Array[Vector2] = relays if x % RELAY_EVERY == 0 and y % RELAY_EVERY == 0 else others
			spots.append(Vector2(x, y) * STEP)
	var nearer: Callable = func(a: Vector2, b: Vector2) -> bool: return a.length_squared() < b.length_squared()
	relays.sort_custom(nearer)
	others.sort_custom(nearer)
	var core_at: Vector2 = Vector2.ONE * world_size * 0.5
	var placed: int = 0
	var turn: int = 0
	var tried: int = 0
	for offset: Vector2 in relays + others:
		if placed >= building_count:
			break
		var kind: int = BuildingCatalog.TRANSMITTER
		if tried >= relays.size():
			kind = BuildingCatalog.GENERATOR if turn % GENERATOR_EVERY == 0 else TURRETS[turn % TURRETS.size()]
		tried += 1
		if _place((core_at + offset).floor() + Vector2(0.5, 0.5), kind):
			placed += 1
			turn += 1 if kind != BuildingCatalog.TRANSMITTER else 0
		if tried % placed_per_frame == 0:
			_status.text = "Building the base: %d of %d" % [placed, building_count]
			await get_tree().process_frame


func _place(at: Vector2, kind: int) -> bool:
	var buildings: Buildings = _main.buildings
	if not buildings.layout.can_place(at) or not _main.player_actions.open_ground(at):
		return false
	var slot: int = buildings.place(at, kind)
	if slot == BuildingLayout.NO_BUILDING:
		return false
	buildings.debug_complete(slot)
	if BuildingCatalog.is_turret(kind):
		# The pool can't fill thousands of magazines at once.
		buildings._ammo[slot] = buildings.magazine_of(kind)
		_main.gpu_world.add_ammo(slot, buildings.magazine_of(kind))
	return true


# Wears a turret in view down to nothing on the GPU, as enemies would, and times the alert.
func _wreck_one() -> void:
	var slot: int = _turret_in_view()
	if slot == BuildingLayout.NO_BUILDING:
		_status.text = "No turret in view to wreck."
		await get_tree().create_timer(1.0).timeout
		return
	var buildings: Buildings = _main.buildings
	var kind: int = buildings.layout.kind_of(slot)
	var cost: int = BuildingCatalog.COSTS[kind]
	var title: String = "%s #%d" % [BuildingCatalog.NAMES[kind], slot]
	var rubble: int = _main.run_state.amount_of(ResourceCatalog.RUBBLE)
	_main.run_state.spend(rubble, ResourceCatalog.RUBBLE, "Scale base")
	buildings._paid[slot] = cost
	_main.gpu_world.set_turret(slot, buildings.layout.position_of(slot), kind, 0.0, 0.0, 0.0, BuildingCatalog.HP[kind])
	var started: int = Time.get_ticks_msec()
	while not _alert_shown():
		_status.text = "%s wrecked %.1f s ago, no alert yet" % [title, (Time.get_ticks_msec() - started) / 1000.0]
		await get_tree().process_frame
	_status.text = "%s wrecked: the alert took %.1f s" % [title, (Time.get_ticks_msec() - started) / 1000.0]
	print(_status.text)
	await get_tree().create_timer(wreck_stays).timeout
	_main.run_state.add(ResourceCatalog.RUBBLE, cost + rubble, "Scale base")
	while _alert_shown() or not buildings.layout.is_built(slot):
		_status.text = "%s is being rebuilt" % title
		await get_tree().process_frame


func _alert_shown() -> bool:
	for alert: AlertBoard.Alert in _main.hud._board.alerts(Time.get_ticks_msec()):
		if alert.id == RUIN_ALERT:
			return true
	return false


# A random built turret in the middle of the view.
func _turret_in_view() -> int:
	var view: Rect2 = get_viewport().get_canvas_transform().affine_inverse() * get_viewport_rect()
	var layout: BuildingLayout = _main.buildings.layout
	var found: Array[int] = []
	for slot: int in layout.slots_in_rect(view.grow(-view.size.y * 0.25)):
		if layout.is_built(slot) and BuildingCatalog.is_turret(layout.kind_of(slot)):
			found.append(slot)
	return BuildingLayout.NO_BUILDING if found.is_empty() else found.pick_random()
