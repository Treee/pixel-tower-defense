class_name NoiseMap
extends RefCounted
## Noise (user, 2026-12-17; DESIGN.md "Stream, surges and noise"): what the player does makes
## noise (breaking rock and mining loud, shots quiet, construction). Noise spreads out over a
## coarse grid and fades, so a busy base sends a cloud out into the land. Stone dampens it: it
## moves between two cells as freely as the more closed of them is open, so it runs along the
## tunnels and caverns and barely seeps through solid rock. Nests it reaches stream harder, dens
## it reaches grow restless (NestDirector.listen, DenDirector.listen).
## Pure data (no nodes), so it can be unit tested.

## Openness samples the solid mask every this many px each way.
const SAMPLE: int = 4

## Cell size in world pixels (each side).
var cell: float = 16.0
## Seconds (game time) for noise to fade to half.
var half_life: float = 90.0
## How fast noise spreads: the share of a cell's noise that moves out to its four neighbours per
## second. Spread reach grows with sqrt(spread × time), so this sets how far a cloud gets before
## it fades.
var spread: float = 2.0
## How much noise still moves between cells that are solid rock (0..1 of what open ground
## carries). Above zero, so a sealed pocket still hears a little of a fight next door.
var rock_carry: float = 0.05

var _size: int = 0
var _noise: PackedFloat32Array = PackedFloat32Array()
var _next: PackedFloat32Array = PackedFloat32Array()
## Share of each cell that is open (not solid), 0..1; 1 everywhere until update_openness.
var _open: PackedFloat32Array = PackedFloat32Array()
## How freely noise moves from each cell to its right and lower neighbour (rock_carry..1).
var _carry_right: PackedFloat32Array = PackedFloat32Array()
var _carry_down: PackedFloat32Array = PackedFloat32Array()
## The next cell row update_openness samples (it works through the grid a few rows a call).
var _open_row: int = 0


func _init(world_size: int = 512, cell_px: float = 16.0, fade_half_life: float = 90.0,
		spread_rate: float = 2.0) -> void:
	cell = cell_px
	half_life = fade_half_life
	spread = spread_rate
	_size = ceili(world_size / cell)
	_noise.resize(_size * _size)
	_next.resize(_size * _size)
	_open.resize(_size * _size)
	_open.fill(1.0)
	_carry_right.resize(_size * _size)
	_carry_right.fill(1.0)
	_carry_down.resize(_size * _size)
	_carry_down.fill(1.0)


## Cells per side.
func size() -> int:
	return _size


## Adds [param amount] of noise at [param at] (a world position).
func add(at: Vector2, amount: float) -> void:
	var index: int = _index(_cell_of(at))
	if index >= 0 and amount > 0.0:
		_noise[index] += amount


## The noise in the cell holding [param at] (a world position); 0 off the map.
func noise_at(at: Vector2) -> float:
	var index: int = _index(_cell_of(at))
	return _noise[index] if index >= 0 else 0.0


## Lets [param seconds] of game time pass: noise spreads to the neighbouring cells and fades.
## Spreading runs in steps that move at most half a cell's noise each (every cell keeps at
## least half its own, so it stays smooth and stable) however long the call is. Nothing leaves
## over the map's edge.
func step(seconds: float) -> void:
	if seconds <= 0.0:
		return
	var share_total: float = spread * seconds
	var steps: int = maxi(ceili(share_total / 0.5), 1)
	var share: float = share_total / steps # Per step, split between the four neighbours.
	for s: int in steps:
		_spread_once(share)
	var keep: float = pow(0.5, seconds / half_life)
	for i: int in _noise.size():
		_noise[i] *= keep


func _spread_once(share: float) -> void:
	var quarter: float = share * 0.25
	# Each edge between two neighbours moves up to a quarter share from the louder to the quieter
	# one, as freely as the rock between them lets it; worked out once per edge and given to
	# both sides (the same both ways, so nothing is lost).
	_next = _noise.duplicate()
	var last: int = _size - 1
	for y: int in _size:
		var row: int = y * _size
		for x: int in last:
			var i: int = row + x
			var flow: float = (_noise[i + 1] - _noise[i]) * quarter * _carry_right[i]
			_next[i] += flow
			_next[i + 1] -= flow
	for i: int in last * _size:
		var flow: float = (_noise[i + _size] - _noise[i]) * quarter * _carry_down[i]
		_next[i] += flow
		_next[i + _size] -= flow
	var swap: PackedFloat32Array = _noise
	_noise = _next
	_next = swap


## Samples [param rows] cell rows of [param masks] (WorldMasks.SOLID, every [constant SAMPLE]
## px, so a 7 px tunnel is still seen), carrying on where the last call stopped: the whole grid
## takes size() / rows calls, which keeps each call cheap. Then works out how freely noise moves
## between the cells it touched and their neighbours.
func update_openness(masks: WorldMasks, rows: int) -> void:
	if not masks.is_ready():
		return
	var per_side: int = maxi(floori(cell / SAMPLE), 1)
	var first: int = _open_row
	for r: int in mini(rows, _size):
		var cy: int = (first + r) % _size
		for cx: int in _size:
			var open: int = 0
			var seen: int = 0
			for sy: int in per_side:
				var py: int = floori(cy * cell + (sy + 0.5) * SAMPLE)
				if py >= masks.size:
					break
				for sx: int in per_side:
					var px: int = floori(cx * cell + (sx + 0.5) * SAMPLE)
					if px >= masks.size:
						break
					seen += 1
					if masks.bytes[py * masks.size + px] & WorldMasks.SOLID == 0:
						open += 1
			_open[cy * _size + cx] = open / float(seen) if seen > 0 else 0.0
	_open_row = (first + mini(rows, _size)) % _size
	# The carries of the rows touched and the row above them (its downward carry changed).
	for r: int in mini(rows, _size) + 1:
		_update_carry((first - 1 + r + _size) % _size)


## Sets every cell's open share at once ([param open] has size() × size() values, 0..1), for
## unit tests.
func set_openness(open: PackedFloat32Array) -> void:
	if open.size() != _open.size():
		return
	_open = open.duplicate()
	for y: int in _size:
		_update_carry(y)


## How open the cell at [param at] is (0 solid rock .. 1 open ground).
func openness_at(at: Vector2) -> float:
	var index: int = _index(_cell_of(at))
	return _open[index] if index >= 0 else 0.0


func _update_carry(y: int) -> void:
	for x: int in _size:
		var i: int = y * _size + x
		if x < _size - 1:
			_carry_right[i] = _carry(_open[i], _open[i + 1])
		if y < _size - 1:
			_carry_down[i] = _carry(_open[i], _open[i + _size])


# Noise moves between two cells as freely as the more closed one is open (a tunnel's mouth sets
# the flow, not the cavern behind it).
func _carry(a: float, b: float) -> float:
	return lerpf(rock_carry, 1.0, minf(a, b))


func clear() -> void:
	_noise.fill(0.0)


## Noise in the cell at [param at].
func level_at(at: Vector2) -> float:
	var index: int = _index(_cell_of(at))
	return _noise[index] if index >= 0 else 0.0


## All the noise on the map (spreading keeps it; only fading lowers it).
func total() -> float:
	var sum: float = 0.0
	for value: float in _noise:
		sum += value
	return sum


## The grid as an image for the overlay: one pixel per cell, colored along [param colors] and
## reaching its last color at [param full] noise (a square root, so faint noise far out still
## shows). Silent cells get the first color.
func to_image(full: float, colors: Gradient) -> Image:
	var data: PackedByteArray = PackedByteArray()
	data.resize(_noise.size() * 4)
	var silent: int = colors.sample(0.0).to_abgr32() # Little endian, so the bytes read R, G, B, A.
	for i: int in _noise.size():
		var color: int = silent
		if _noise[i] > 0.0:
			color = colors.sample(minf(sqrt(_noise[i] / maxf(full, 0.001)), 1.0)).to_abgr32()
		data.encode_u32(i * 4, color)
	return Image.create_from_data(_size, _size, false, Image.FORMAT_RGBA8, data)


func _cell_of(at: Vector2) -> Vector2i:
	return Vector2i(floori(at.x / cell), floori(at.y / cell))


func _index(c: Vector2i) -> int:
	if c.x < 0 or c.y < 0 or c.x >= _size or c.y >= _size:
		return -1
	return c.y * _size + c.x
