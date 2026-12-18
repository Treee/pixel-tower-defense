class_name WaveCarousel
extends PanelContainer
## The top-center wave strip: a few past, the current and a few coming waves as tiles
## (WaveTile), always centered on the current wave (the one being fought, or the next one
## during a break). Past waves come from the wave log (their real plan and what happened), the
## next one is the official forecast, and later ones come from WaveDirector.plan_for, which has
## no side effects: their make-up is fixed by the run's seed, but which nests they stream from
## can still change, so they are marked provisional. It shows as many tiles as fit
## (fit_width): up to 2 before and 2 after the current one. The tiles join into one bar; the
## time controls hang centered under it (FloatingHud's TopCenter).

const TILE_SCENE: PackedScene = preload("res://game/ui/hud/wave_tile.tscn")
const MAX_TILES: int = 5
const MIN_TILES: int = 2
## How many waves ahead the strip shows (only a few: further plans read "unknown").
const LOOKAHEAD: int = 2
## Width of everything but the tiles (the panel's margins), for fit_width.
const EXTRA_WIDTH: float = 16.0
## Vertical padding of the strip's panel.
const PAD_Y: float = 2.0
const TILE_GAP: float = 0.0

var _log: WaveLog
var _plan_source: Callable
var _salvage_share: float = 1.0
var _current: int = 1
var _active: bool = false
var _shown: int = MAX_TILES
var _future: Dictionary[int, WavePlan] = {}
var _tiles: Array[WaveTile] = []

@onready var tile_row: HBoxContainer = %Tiles


func _ready() -> void:
	var style: StyleBox = get_theme_stylebox(&"panel").duplicate()
	style.content_margin_top = PAD_Y
	style.content_margin_bottom = PAD_Y
	add_theme_stylebox_override(&"panel", style)
	for i: int in MAX_TILES:
		var tile: WaveTile = TILE_SCENE.instantiate()
		tile_row.add_child(tile)
		_tiles.append(tile)


## Hands down where waves come from: [param wave_log] for past waves, [param plan_source] (a
## Callable taking a wave number and returning its WavePlan, WaveDirector.plan_for) for coming
## ones.
func setup(wave_log: WaveLog, plan_source: Callable) -> void:
	_log = wave_log
	_plan_source = plan_source
	_refresh()


## Wave [param current] is being fought ([param active]) or is next (in a break).
func show_state(current: int, active: bool) -> void:
	_current = maxi(current, 1)
	_active = active
	_refresh()


## The forecast changed (a new wave, nests changed, or debris efficiency): coming waves are
## planned again.
func forecast_changed(plan: WavePlan, salvage_share: float) -> void:
	_future.clear()
	_future[plan.wave] = plan
	_salvage_share = salvage_share
	_refresh()


## Shows as many tiles as fit in [param width] (HUD pixels), between MIN_TILES and MAX_TILES.
func fit_width(width: float) -> void:
	var count: int = MAX_TILES
	while count > MIN_TILES and width_for(count) > width:
		count -= 1
	if count != _shown:
		_shown = count
		_refresh()


static func width_for(count: int) -> float:
	return count * (WaveTile.WIDTH + TILE_GAP) + EXTRA_WIDTH


## Tiles before the focus when [param count] are shown (the rest come after it).
static func tiles_before(count: int) -> int:
	return (count - 1) >> 1


## What a tile for wave [param number] shows, with wave [param current] being fought
## ([param active]) or next.
static func state_of(number: int, current: int, active: bool) -> WaveTile.State:
	if number < 1:
		return WaveTile.State.EMPTY
	if number < current:
		return WaveTile.State.DONE
	if number == current:
		return WaveTile.State.ACTIVE if active else WaveTile.State.NEXT
	if active and number == current + 1:
		return WaveTile.State.NEXT
	if number <= current + LOOKAHEAD:
		return WaveTile.State.PROVISIONAL
	return WaveTile.State.UNKNOWN


func _refresh() -> void:
	if _tiles.is_empty() or _log == null:
		return
	var first: int = maxi(_current - tiles_before(_shown), 1) # No empty tiles before wave 1.
	for i: int in _tiles.size():
		var tile: WaveTile = _tiles[i]
		var number: int = first + i
		tile.visible = i < _shown and number <= _current + LOOKAHEAD # Never a tile for an unknown wave.
		if not tile.visible:
			continue
		var tile_state: WaveTile.State = state_of(number, _current, _active)
		var record: WaveLog.Record = _log.record_of(number) if number >= 1 else null
		tile.show_wave(number, tile_state, _plan_of(number, tile_state, record), record, _salvage_share,
			number == _current)


func _plan_of(number: int, tile_state: WaveTile.State, record: WaveLog.Record) -> WavePlan:
	match tile_state:
		WaveTile.State.DONE, WaveTile.State.ACTIVE:
			return record.plan if record != null else null
		WaveTile.State.NEXT, WaveTile.State.PROVISIONAL:
			if not _future.has(number) and _plan_source.is_valid():
				_future[number] = _plan_source.call(number)
			return _future.get(number)
	return null
