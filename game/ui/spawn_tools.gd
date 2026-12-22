class_name SpawnTools
extends ScrollContainer
## The debug panel's Spawns tab: sandbox mode (no automatic waves) and a spawn controller that
## builds one enemy variant (kind, level, size, element, affixes) and spawns a group of it at
## the wave's spawn sites, the map edges, where the player clicks or at every spawn point the
## player placed, once or again every few seconds. Only signals; main spawns.

## Sandbox mode switched.
signal sandbox_changed(on: bool)
## Spawn [param variant] (its count included) at wave level [param level]'s toughness,
## [param where] being one of WHERE's indices (not "where I click": see click_spawn_changed;
## WHERE_POINTS = the whole group at each spawn point).
signal spawn_requested(variant: EnemyVariant, level: int, where: int)
## Spawn [param variant] (its count included) as pixel horde stacks at wave level
## [param level]'s toughness (the "Pixel horde" box with a kind the horde holds), [param where]
## as in spawn_requested.
signal horde_spawn_requested(variant: EnemyVariant, level: int, where: int)
## Click-to-spawn switched on or off: while on, each click on the map spawns the group there.
signal click_spawn_changed(on: bool)
## Placing spawn points switched on or off (the "Place points" toggle, off by default): while
## on, a left click on the map adds a point and a right click removes the nearest.
signal points_tool_changed(on: bool)
signal clear_points_requested
signal kill_all_requested
## Stream mode switched (feel test: no breaks, enemies all the time, surges).
signal stream_changed(on: bool)
## Start a surge now (stream mode).
signal surge_requested

## Where spawns appear: [label, GpuWorld.SpawnMode].
const WHERE: Array[Array] = [
	["Wave sites", GpuWorld.SpawnMode.SITES], ["Map edges", GpuWorld.SpawnMode.EDGES],
	["Where I click", GpuWorld.SpawnMode.POINT], ["Spawn points", GpuWorld.SpawnMode.POINT],
]
const WHERE_CLICK: int = 2
const WHERE_POINTS: int = 3
const ELEMENT_NAMES: Array[String] = ["None", "Fire", "Frost", "Electric", "Acid"]
## How tough a level's enemies are (WaveDirector.plan_for(level).hp_scale); main sets it.
var hp_scale_for: Callable

@onready var _sandbox: CheckButton = %Sandbox
@onready var _stream: CheckButton = %Stream
@onready var _surge: Button = %Surge
@onready var _kind: OptionButton = %Kind
@onready var _level: SpinBox = %Level
@onready var _size: SpinBox = %Size
@onready var _element: OptionButton = %Element
@onready var _count: SpinBox = %Count
@onready var _where: OptionButton = %Where
@onready var _fast: CheckBox = %Fast
@onready var _tough: CheckBox = %Tough
@onready var _sapper: CheckBox = %Sapper
@onready var _boss: CheckBox = %Boss
@onready var _pixel: CheckBox = %Pixel
@onready var _summary: Label = %Summary
@onready var _spawn: Button = %Spawn
@onready var _repeat: CheckBox = %Repeat
@onready var _repeat_seconds: SpinBox = %RepeatSeconds
@onready var _repeat_timer: Timer = %RepeatTimer
@onready var _clear_points: Button = %ClearPoints
@onready var _place_points: Button = %PlacePoints
@onready var _points_hint: Label = %PointsHint

var _point_count: int = 0


func _ready() -> void:
	for kind_name: String in EnemyCatalog.NAMES:
		_kind.add_item(kind_name)
	for element_name: String in ELEMENT_NAMES:
		_element.add_item(element_name)
	for row: Array in WHERE:
		_where.add_item(row[0])
	_sandbox.toggled.connect(func(on: bool) -> void: sandbox_changed.emit(on))
	_stream.toggled.connect(_on_stream_toggled)
	_surge.pressed.connect(func() -> void: surge_requested.emit())
	_kind.item_selected.connect(_on_kind_selected)
	_where.item_selected.connect(_on_where_selected)
	for spin: SpinBox in [_level, _size, _count]:
		spin.value_changed.connect(func(_value: float) -> void: _refresh())
	_element.item_selected.connect(func(_index: int) -> void: _refresh())
	for box: CheckBox in [_fast, _tough, _sapper, _boss]:
		box.toggled.connect(func(_on: bool) -> void: _refresh())
	_spawn.pressed.connect(_on_spawn_pressed)
	_pixel.toggled.connect(func(_on: bool) -> void: _refresh())
	%KillAll.pressed.connect(func() -> void: kill_all_requested.emit())
	_clear_points.pressed.connect(func() -> void: clear_points_requested.emit())
	_place_points.toggled.connect(func(on: bool) -> void: points_tool_changed.emit(on))
	_repeat.toggled.connect(_on_repeat_toggled)
	_repeat_seconds.value_changed.connect(func(seconds: float) -> void: _repeat_timer.wait_time = seconds)
	_repeat_timer.timeout.connect(_on_spawn_pressed)
	_on_kind_selected(0)
	_on_where_selected(0)


## True when the group goes out as pixel horde stacks (the box ticked, and a Swarm the horde can
## hold: 1 px, plain or an element, no affixes).
func as_horde() -> bool:
	return _pixel.button_pressed and GpuWorld.routes_to_horde(variant())


func _on_spawn_pressed() -> void:
	if _where.selected == WHERE_CLICK:
		return # Clicks spawn (a repeat left running when the choice changed does nothing).
	if as_horde():
		horde_spawn_requested.emit(variant(), int(_level.value), _where.selected)
	else:
		spawn_requested.emit(variant(), int(_level.value), _where.selected)


## The group as set up now.
func variant() -> EnemyVariant:
	var affixes: int = (EnemyVariant.FAST if _fast.button_pressed else 0) | (EnemyVariant.TOUGH if _tough.button_pressed else 0) \
		| (EnemyVariant.SAPPER if _sapper.button_pressed else 0) | (EnemyVariant.BOSS if _boss.button_pressed else 0)
	return make_variant(_kind.selected, int(_level.value), int(_size.value), _element.selected, affixes, int(_count.value))


## The spawn [param where] stands for (a GpuWorld.SpawnMode).
static func spawn_mode(where: int) -> GpuWorld.SpawnMode:
	return WHERE[clampi(where, 0, WHERE.size() - 1)][1]


## An enemy variant from the controller's choices; the body is never smaller than its kind's.
static func make_variant(kind: int, level: int, size: int, element: int, affixes: int, count: int) -> EnemyVariant:
	var result: EnemyVariant = EnemyVariant.new(kind, maxi(count, 1))
	result.level = maxi(level, 1)
	result.size = maxi(size, EnemyCatalog.SIZES[kind])
	result.element = element
	result.affixes = affixes
	return result


## Shows sandbox mode as main has it, without emitting.
func show_sandbox(on: bool) -> void:
	_sandbox.set_pressed_no_signal(on)


## Shows stream mode as main has it, without emitting.
func show_stream(on: bool) -> void:
	_stream.set_pressed_no_signal(on)
	_surge.disabled = not on


func _on_stream_toggled(on: bool) -> void:
	_surge.disabled = not on
	stream_changed.emit(on)


## Shows how many spawn points there are, without emitting.
func show_point_count(count: int) -> void:
	_point_count = count
	_update_spawn_button()


## Switches the map-click tools off when the panel closes: click-to-spawn goes back to the wave
## sites; spawn points stay (a repeat keeps spawning there) but "Place points" goes off, so
## clicks build again.
func stop_tools() -> void:
	if _where.selected == WHERE_CLICK:
		_where.select(0)
		_on_where_selected(0)
	_place_points.button_pressed = false


func _on_repeat_toggled(on: bool) -> void:
	if on:
		_repeat_timer.start(_repeat_seconds.value)
	else:
		_repeat_timer.stop()


func _on_kind_selected(index: int) -> void:
	_size.min_value = EnemyCatalog.SIZES[index]
	_refresh()


func _on_where_selected(index: int) -> void:
	var points: bool = index == WHERE_POINTS
	_clear_points.visible = points
	_place_points.visible = points
	_points_hint.visible = points
	if not points:
		_place_points.button_pressed = false
	_update_spawn_button()
	click_spawn_changed.emit(index == WHERE_CLICK)


func _update_spawn_button() -> void:
	var click: bool = _where.selected == WHERE_CLICK
	var no_points: bool = _where.selected == WHERE_POINTS and _point_count == 0
	_spawn.disabled = click or no_points
	_spawn.text = "Click the map to spawn" if click else ("Place spawn points first" if no_points else "Spawn")
	_points_hint.text = "With Place points on, left click the map: add a point · right click: remove one · %d placed" % _point_count


func _refresh() -> void:
	var group: EnemyVariant = variant()
	var text: String = group.label()
	if as_horde():
		text = "%d × %s as pixel horde" % [group.count, group.display_name()]
	if hp_scale_for.is_valid():
		text += " · %.1f HP each" % group.max_hp(hp_scale_for.call(group.level))
	_summary.text = text
	_summary.tooltip_text = group.description()
