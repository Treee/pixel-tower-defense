class_name PowerLayer
extends OverlayLayer
## Build speed (DESIGN.md "Overlays", "Remote build power"): where the relays speed up building
## and repair. Green where a working relay (the core or a built transmitter) helps, stronger
## the more build rate adds up there; blue where only a transmitter blueprint will once built;
## red where the only relays in reach are dark (knocked out by an EMP); clear where a site has
## only its own rate. Read again only when the relays or their rates change.

## World pixels per field pixel. 4: a 28 px reach covers ~150 cells.
const CELL: float = 4.0

## What a cell holds, best first: the order the colors win in.
enum Cover { NONE, PLANNED, DARK, POWERED }

const COLORS: Dictionary[int, Color] = {
	Cover.POWERED: Color(0.3, 1.0, 0.45, 0.28),
	Cover.DARK: Color(1.0, 0.25, 0.2, 0.4),
	Cover.PLANNED: Color(0.35, 0.65, 1.0, 0.28),
}
## Added build rate (per second) at which the green is strongest, and how faint it starts.
const FULL_RATE: float = 40.0
const MIN_ALPHA: float = 0.14
const MAX_ALPHA: float = 0.42

var _buildings: Buildings
var _world_size: int = 0
var _signature: String = ""
## The last grid (a Cover per cell, row by row), and the build rate the working relays add in
## each cell, for the tooltip.
var grid: PackedByteArray = PackedByteArray()
var rates: PackedFloat32Array = PackedFloat32Array()


func _init(buildings: Buildings = null, world_size: int = 0) -> void:
	id = &"power"
	title = "Build speed"
	hint = "Where transmitters and the core speed up building and repair. Elsewhere things still get built, only slower."
	cell = CELL
	_buildings = buildings
	_world_size = world_size
	keys = [
		{color = COLORS[Cover.POWERED], text = "Faster (stronger = faster)"},
		{color = COLORS[Cover.PLANNED], text = "Once blueprints are built"},
		{color = COLORS[Cover.DARK], text = "Transmitter dark (EMP)"},
	]


func shown(on: bool) -> void:
	if on:
		_signature = "" # Read again: relays may have changed while hidden.


func field() -> Image:
	if _buildings == null:
		return null
	var network: Network = _buildings.network
	var layout: BuildingLayout = _buildings.layout
	var dark: PackedInt32Array = PackedInt32Array()
	for relay: int in network.relays():
		if relay != Network.CORE and _buildings.is_dark(relay):
			dark.append(relay)
	var working: Array[Vector3] = [] # x, y, build rate
	var total: float = 0.0
	for relay: int in network.relays():
		if not dark.has(relay):
			var at: Vector2 = network.position_of(relay)
			var rate: float = _buildings.build_rate_of(relay)
			working.append(Vector3(at.x, at.y, rate))
			total += rate
	# Network.version covers transmitters placed, built, sold, wrecked or moved (blueprints
	# too); the total covers upgrades, levels and overdrive.
	var signature: String = "%d|%s|%.2f" % [network.version, dark, total]
	if signature == _signature:
		return null
	_signature = signature
	var relays: Array[Vector3] = [] # x, y, Cover
	for relay: int in network.relays():
		var at: Vector2 = network.position_of(relay)
		relays.append(Vector3(at.x, at.y, Cover.DARK if dark.has(relay) else Cover.POWERED))
	for slot: int in layout.slot_end():
		if layout.has(slot) and layout.kind_of(slot) == BuildingCatalog.TRANSMITTER and not layout.is_built(slot):
			var at: Vector2 = layout.position_of(slot)
			relays.append(Vector3(at.x, at.y, Cover.PLANNED))
	var size: int = ceili(_world_size / CELL)
	grid = coverage_grid(relays, network.link_range, size, CELL)
	rates = rate_grid(working, network.link_range, size, CELL)
	return to_image(grid, size, rates)


func value_at(at: Vector2) -> String:
	var index: int = OverlayLayer.cell_index(at, CELL, ceili(_world_size / CELL))
	if index < 0 or index >= grid.size():
		return ""
	var own: float = _buildings.site_rate() if _buildings != null else 0.0
	return cover_text(grid[index], own + (rates[index] if index < rates.size() else 0.0))


## The tooltip line for a cell holding [param cover] where a lone job gets [param rate] build
## power per second now.
static func cover_text(cover: int, rate: float) -> String:
	var text: String = "Build speed: %s/s" % String.num(rate, 1).trim_suffix(".0")
	match cover:
		Cover.DARK:
			return text + " (transmitter dark)"
		Cover.PLANNED:
			return text + " (faster once blueprints are built)"
	return text


## The build rate added per cell on a [param size]² grid of [param cell_px] cells: each relay
## (x, y in world pixels, z its rate) adds its rate to every cell whose middle lies within
## [param reach].
static func rate_grid(relays: Array[Vector3], reach: float, size: int, cell_px: float) -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(size * size)
	var r: float = reach / cell_px
	for relay: Vector3 in relays:
		var cx: float = relay.x / cell_px
		var cy: float = relay.y / cell_px
		for y: int in range(maxi(floori(cy - r), 0), mini(ceili(cy + r), size)):
			var dy: float = y + 0.5 - cy
			for x: int in range(maxi(floori(cx - r), 0), mini(ceili(cx + r), size)):
				var dx: float = x + 0.5 - cx
				if dx * dx + dy * dy <= r * r:
					out[y * size + x] += relay.z
	return out


## Cover per cell on a [param size]² grid of [param cell_px] cells: each relay (x, y in world
## pixels, z a Cover) marks every cell whose middle lies within [param reach]; where relays
## overlap the higher Cover wins (powered over dark over planned).
static func coverage_grid(relays: Array[Vector3], reach: float, size: int, cell_px: float) -> PackedByteArray:
	var out: PackedByteArray = PackedByteArray()
	out.resize(size * size)
	var r: float = reach / cell_px
	var r_sq: float = r * r
	for relay: Vector3 in relays:
		var cx: float = relay.x / cell_px
		var cy: float = relay.y / cell_px
		var cover: int = int(relay.z)
		for y: int in range(maxi(floori(cy - r), 0), mini(ceili(cy + r), size)):
			var dy: float = y + 0.5 - cy
			for x: int in range(maxi(floori(cx - r), 0), mini(ceili(cx + r), size)):
				var dx: float = x + 0.5 - cx
				if dx * dx + dy * dy <= r_sq and out[y * size + x] < cover:
					out[y * size + x] = cover
	return out


## The grid as a picture: each Cover in its color, NONE clear; with [param rates], the green is
## stronger where more build rate adds up.
static func to_image(grid: PackedByteArray, size: int, rates: PackedFloat32Array = PackedFloat32Array()) -> Image:
	var image: Image = Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	for index: int in grid.size():
		var cover: int = grid[index]
		if cover != Cover.NONE:
			var color: Color = COLORS[cover]
			if cover == Cover.POWERED and index < rates.size():
				color.a = lerpf(MIN_ALPHA, MAX_ALPHA, clampf(rates[index] / FULL_RATE, 0.0, 1.0))
			image.set_pixel(index % size, floori(index / float(size)), color)
	return image
