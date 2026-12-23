# WaveCarousel

`game/ui/hud/wave_carousel.gd` · extends `PanelContainer`

The top-center wave strip: a few past, the current and a few coming waves as tiles (WaveTile), always centered on the current wave (the one being fought, or the next one during a break). Past waves come from the wave log (their real plan and what happened), the next one is the official forecast, and later ones come from WaveDirector.plan_for, which has no side effects: their make-up is fixed by the run's seed, but which nests they stream from can still change, so they are marked provisional. It shows as many tiles as fit (fit_width): up to 2 before and 2 after the current one. The tiles join into one bar; the time controls hang centered under it (FloatingHud's TopCenter).

## Properties

- `@onready tile_row: HBoxContainer = %Tiles`

## Constants

- `LOOKAHEAD: int = 2`: How many waves ahead the strip shows (only a few: further plans read "unknown").
- `EXTRA_WIDTH: float = 16.0`: Width of everything but the tiles (the panel's margins), for fit_width.
- `PAD_Y: float = 2.0`: Vertical padding of the strip's panel.

Also: `TILE_SCENE: PackedScene = preload("res://game/ui/hud/wave_tile.tscn")`, `MAX_TILES: int = 5`, `MIN_TILES: int = 2`, `TILE_GAP: float = 0.0`

## Methods

- `setup(wave_log: WaveLog, plan_source: Callable) -> void`: Hands down where waves come from: *wave_log* for past waves, *plan_source* (a Callable taking a wave number and returning its WavePlan, WaveDirector.plan_for) for coming ones.
- `show_state(current: int, active: bool) -> void`: Wave *current* is being fought (*active*) or is next (in a break).
- `forecast_changed(plan: WavePlan, salvage_share: float) -> void`: The forecast changed (a new wave, nests changed, or debris efficiency): coming waves are planned again.
- `fit_width(width: float) -> void`: Shows as many tiles as fit in *width* (HUD pixels), between MIN_TILES and MAX_TILES.
- `static width_for(count: int) -> float`
- `static tiles_before(count: int) -> int`: Tiles before the focus when *count* are shown (the rest come after it).
- `static state_of(number: int, current: int, active: bool) -> WaveTile.State`: What a tile for wave *number* shows, with wave *current* being fought (*active*) or next.

## Private methods

`_ready`, `_refresh`, `_plan_of`

## In scenes and resources

- `game/ui/hud/wave_carousel.tscn` node `.` (PanelContainer)

## Uses

[WaveLog](WaveLog.md), [WavePlan](WavePlan.md), [WaveTile](WaveTile.md)

## Used by

[FloatingHud](FloatingHud.md), [Hud](Hud.md)

## Tested by

[test_alerts](test_alerts.md)
