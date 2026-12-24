class_name PowerLayer
extends OverlayLayer
## Power coverage (DESIGN.md "Overlays", "Power grid"): where the relays reach. Green where a
## working relay (the core or a built transmitter) powers, builds and repairs; blue where only
## a transmitter blueprint will reach once built (new buildings may already go there); red
## where the only relays in reach are dark (knocked out by an EMP). Read again only when the
## relays change or one goes dark or comes back.

## World pixels per field pixel. 4: a 28 px reach covers ~150 cells.
const CELL: float = 4.0

## What a cell holds, best first: the order the colors win in.
enum Cover { NONE, PLANNED, DARK, POWERED }

const COLORS: Dictionary[int, Color] = {
	Cover.POWERED: Color(0.3, 1.0, 0.45, 0.28),
	Cover.DARK: Color(1.0, 0.25, 0.2, 0.4),
	Cover.PLANNED: Color(0.35, 0.65, 1.0, 0.28),
}

var _buildings: Buildings
var _world_size: int = 0
var _signature: String = ""
## The last grid (a Cover per cell, row by row), for the tooltip.
var grid: PackedByteArray = PackedByteArray()


func _init(buildings: Buildings = null, world_size: int = 0) -> void:
	id = &"power"
	title = "Power coverage"
	hint = "Where the relays reach: what stands there has power, is built and repaired, and new buildings may go there."
	cell = CELL
	_buildings = buildings
	_world_size = world_size
	keys = [
		{color = COLORS[Cover.POWERED], text = "Powered"},
		{color = COLORS[Cover.PLANNED], text = "Once blueprints are built"},
		{color = COLORS[Cover.DARK], text = "Relay dark (EMP)"},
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
	# Network.version covers transmitters placed, built, sold, wrecked or moved (blueprints too).
	var signature: String = "%d|%s" % [network.version, dark]
	if signature == _signature:
		return null
	_signature = signature
	var relays: Array[Vector3] = [] # x, y, Cover
	for relay: int in network.relays():
		var at: Vector2 = network.position_of(relay)
		relays.append(Vector3(at.x, at.y, Cover.DARK if dark.has(relay) else Cover.POWERED))
	for slot: int in layout.slots():
		if layout.kind_of(slot) == BuildingCatalog.TRANSMITTER and not layout.is_built(slot):
			var at: Vector2 = layout.position_of(slot)
			relays.append(Vector3(at.x, at.y, Cover.PLANNED))
	var size: int = ceili(_world_size / CELL)
	grid = coverage_grid(relays, network.link_range, size, CELL)
	return to_image(grid, size)


func value_at(at: Vector2) -> String:
	var index: int = OverlayLayer.cell_index(at, CELL, ceili(_world_size / CELL))
	if index < 0 or index >= grid.size():
		return ""
	return cover_text(grid[index])


## The tooltip line for a cell holding [param cover].
static func cover_text(cover: int) -> String:
	match cover:
		Cover.POWERED:
			return "Power: powered"
		Cover.DARK:
			return "Power: relay dark (EMP)"
		Cover.PLANNED:
			return "Power: once blueprints are built"
	return "Power: no relay reaches"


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


## The grid as a picture: each Cover in its color, NONE clear.
static func to_image(grid: PackedByteArray, size: int) -> Image:
	var image: Image = Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	for index: int in grid.size():
		var cover: int = grid[index]
		if cover != Cover.NONE:
			image.set_pixel(index % size, floori(index / float(size)), COLORS[cover])
	return image
