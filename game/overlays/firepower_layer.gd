class_name FirepowerLayer
extends OverlayLayer
## Firepower (DESIGN.md "Overlays"): raw damage per second that can reach each cell, every
## built turret's rough DPS (Buildings.turret_dps) added over its range, not split by element.
## Blue where one weak gun reaches, through yellow to red where the most guns overlap. Read
## again only when the turrets change (count, DPS or place), so a quiet base costs nothing.
## The grid and its picture are built on a worker thread (about 12 ms for 500 turrets).

## World pixels per field pixel. 4: a 23 px gun covers ~110 cells.
const CELL: float = 4.0

var _buildings: Buildings
var _world_size: int = 0
## The hash of the turrets last drawn (place, range, DPS), and whether there is one.
var _signature: int = 0
var _drawn: bool = false
## The last grid (DPS per cell, row by row) and its highest cell, for the legend.
var grid: PackedFloat32Array = PackedFloat32Array()
var highest: float = 0.0


func _init(buildings: Buildings = null, world_size: int = 0) -> void:
	id = &"firepower"
	title = "Firepower"
	hint = "Damage per second that can reach each spot: every turret's DPS added over its range."
	cell = CELL
	_buildings = buildings
	_world_size = world_size
	ramp = Gradient.new()
	ramp.set_color(0, Color(0.2, 0.45, 1.0, 0.3))
	ramp.add_point(0.5, Color(1.0, 0.85, 0.2, 0.5))
	ramp.set_color(ramp.get_point_count() - 1, Color(1.0, 0.18, 0.1, 0.7))
	legend_low = "0"


func shown(on: bool) -> void:
	if on:
		_drawn = false # Read again: turrets may have changed while hidden.
		drop_build()


func field() -> Image:
	if _buildings == null:
		return null
	var turrets: Array[Vector4] = []
	var layout: BuildingLayout = _buildings.layout
	for slot: int in layout.slot_end():
		var kind: int = layout.kind_of(slot)
		if not BuildingCatalog.is_turret(kind) or not layout.is_built(slot):
			continue
		var dps: float = _buildings.turret_dps(slot)
		var reach: float = BuildingCatalog.RANGES[kind] * _buildings.combat_scales(kind).z
		var at: Vector2 = layout.position_of(slot)
		turrets.append(Vector4(at.x, at.y, reach, dps))
	# Exact, not a sum compared roughly: one gun's small move must show in a base of hundreds.
	var signature: int = turrets.hash()
	if _drawn and signature == _signature:
		return null
	# A copy of the ramp: the drawer reads this one on the main thread.
	var colors: Gradient = ramp.duplicate() as Gradient
	if start_build(FirepowerLayer._build.bind(turrets, ceili(_world_size / CELL), colors)):
		_signature = signature
		_drawn = true
	return null


# On a worker thread: the grid, its highest cell and its picture.
static func _build(turrets: Array[Vector4], size: int, colors: Gradient) -> Dictionary:
	var values: PackedFloat32Array = firepower_grid(turrets, size, CELL)
	var top: float = 0.0
	for value: float in values:
		top = maxf(top, value)
	return {grid = values, highest = top, image = to_image(values, size, top, colors)}


func _take_build(built: Variant) -> Image:
	grid = built.grid
	highest = built.highest
	legend_high = "%d DPS" % roundi(highest)
	return built.image


func value_at(at: Vector2) -> String:
	var index: int = OverlayLayer.cell_index(at, CELL, ceili(_world_size / CELL))
	if index < 0 or index >= grid.size():
		return ""
	var dps: float = grid[index]
	return "Firepower: %d DPS" % roundi(dps) if dps > 0.0 else "Firepower: no turret reaches"


## DPS per cell on a [param size]² grid of [param cell_px] cells: each turret (x, y, range,
## dps in world pixels) adds its dps to every cell whose middle lies within its range.
static func firepower_grid(turrets: Array[Vector4], size: int, cell_px: float) -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(size * size)
	for turret: Vector4 in turrets:
		var reach: float = turret.z / cell_px
		var cx: float = turret.x / cell_px
		var cy: float = turret.y / cell_px
		var reach_sq: float = reach * reach
		for y: int in range(maxi(floori(cy - reach), 0), mini(ceili(cy + reach), size)):
			var dy: float = y + 0.5 - cy
			for x: int in range(maxi(floori(cx - reach), 0), mini(ceili(cx + reach), size)):
				var dx: float = x + 0.5 - cx
				if dx * dx + dy * dy <= reach_sq:
					out[y * size + x] += turret.w
	return out


## The grid as a picture: empty cells clear, the rest colored along [param colors] by the
## square root of their share of [param top] (so a lone gun still shows next to a kill zone).
static func to_image(values: PackedFloat32Array, size: int, top: float, colors: Gradient) -> Image:
	var image: Image = Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	if top <= 0.0:
		return image
	for index: int in values.size():
		var value: float = values[index]
		if value > 0.0:
			image.set_pixel(index % size, floori(index / float(size)), colors.sample(sqrt(value / top)))
	return image
