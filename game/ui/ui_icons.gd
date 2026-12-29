class_name UiIcons
extends RefCounted
## Pixel icons for the UI, made in code (the project has no art files). Buildings use the same
## 5x5 glyphs the GPU draws their bodies with (BuildingCatalog.GLYPHS), so a button looks like
## the building on the map. Resources and tools are small pictures written as text rows ('#'
## lit, '+' shade, anything else empty); content without a picture gets the missing icon, so
## new or modded entries never break the UI. Icons are scaled up with nearest-neighbor here,
## so they stay crisp whatever the control's texture filter is. Results are cached.

## Default upscale: 5x5 glyphs become 15 px, 7x7 pictures 21 px.
const SCALE: int = 3
## Enemy thumbnails draw bodies this many pixels bigger than on the map (see enemy()).
const THUMB_GROWTH: int = 3
## Unlit glyph pixels: the kind's color at this brightness, as on the map.
const GLYPH_SHADE: float = 0.3

## Pictures for the resources, by ResourceCatalog id (7x7).
const RESOURCE_ROWS: Array[PackedStringArray] = [
	# Rubble: a pile of chunks.
	[".......", "...#...", "..#+#..", ".#+#+#.", "#+#+#+#", "#######", "......."],
	# Ore: a faceted nugget.
	[".......", "..###..", ".#+###.", "#+####+", ".####+.", "..#+#..", "......."],
	# Power: a bolt.
	["....##.", "...##..", "..##...", ".#####.", "...##..", "..##...", ".##...."],
	# Essence: a drop.
	["...#...", "..###..", "..###..", ".##+##.", ".#+###.", ".#####.", "..###.."],
]
## Pictures for the non-building tools (7x7).
const TOOL_ROWS: Dictionary[int, PackedStringArray] = {
	# Wall: bricks.
	BuildController.TOOL_WALL: [".......", "###.###", "+++.+++", ".......", "#.###.#", "+.+++.+", "......."],
	# Mark: a flag.
	BuildController.TOOL_MARK: [".#####.", ".#####.", ".####..", ".#.....", ".#.....", ".#.....", "###...."],
}
const TOOL_COLORS: Dictionary[int, Color] = {
	BuildController.TOOL_WALL: Color(0.85, 0.72, 0.5),
	BuildController.TOOL_MARK: Color(1.0, 0.62, 0.2),
}
## Control symbols, drawn white so a Button's theme icon colors tint them (hover, pressed,
## disabled).
const SYMBOL_ROWS: Dictionary[StringName, PackedStringArray] = {
	&"play": [".#.....", ".##....", ".###...", ".####..", ".###...", ".##....", ".#....."],
	&"pause": [".##.##.", ".##.##.", ".##.##.", ".##.##.", ".##.##.", ".##.##.", ".##.##."],
	&"slower": [".......", "..#..#.", ".##.##.", "######.", ".##.##.", "..#..#.", "......."],
	&"faster": [".......", ".#..#..", ".##.##.", ".######", ".##.##.", ".#..#..", "......."],
	&"skip": [".......", ".#...#.", ".##..#.", ".###.#.", ".##..#.", ".#...#.", "......."],
	&"gear": ["..#.#..", ".#####.", "##+.+##", ".#...#.", "##+.+##", ".#####.", "..#.#.."],
	&"upgrade": ["...#...", "..###..", ".#####.", "...#...", "...#...", "...#...", "......."],
	&"core": ["...#...", "..###..", ".##+##.", "##+++##", ".##+##.", "..###..", "...#..."],
	&"build": ["####...", "####...", "..##...", "...##..", "....##.", ".....##", "......#"],
	&"blueprints": ["..###..", ".#...#.", "#.###.#", ".#...#.", "#.###.#", ".#...#.", "..###.."],
	&"stats": [".......", ".....#.", ".....#.", "...#.#.", "...#.#.", ".#.#.#.", "#######"],
	&"resources": [".#####.", "#+++++#", "#######", "#+#+#+#", "#+#+#+#", "#+#+#+#", "#######"],
	&"overlays": ["...#...", ".##.##.", "#.....#", ".##.##.", "#.#.#.#", ".##.##.", "...#..."],
	&"close": [".......", ".#...#.", "..#.#..", "...#...", "..#.#..", ".#...#.", "......."],
	&"pin": ["..###..", "..###..", "..###..", ".#####.", "...#...", "...#...", "...#..."],
	&"left": ["....#..", "...##..", "..###..", ".####..", "..###..", "...##..", "....#.."],
	&"right": ["..#....", "..##...", "..###..", "..####.", "..###..", "..##...", "..#...."],
	&"now": ["...#...", "..###..", ".#####.", "...#...", "...#...", ".#####.", "......."],
	&"kills": [".#####.", "#######", "#..#..#", "#######", ".##.##.", ".#####.", ".#.#.#."],
	&"tech": ["...#...", "..###..", ".##+##.", "###+###", ".##+##.", "..###..", "...#..."],
	# Problems and events (alerts and markers over buildings).
	&"no_ammo": [".#####.", ".#...#.", ".#...#.", ".#...#.", ".#...#.", ".#...#.", ".#####."],
	&"emp": ["....##.", "...##..", "..##...", ".#####.", "...##..", "..##...", ".##...."],
	&"ruin": ["###.###", "##..###", "###.##.", "##.####", "###..##", "####.##", "###.###"],
	&"full": ["#######", "#.....#", "#######", "#######", "#######", "#######", "#######"],
	&"alert": ["...#...", "..###..", "..###..", "..###..", "...#...", ".......", "...#..."],
	&"den": [".......", "..###..", ".#...#.", "#..#..#", ".#...#.", "..###..", "......."],
	&"nest": ["#..#..#", ".#.#.#.", "..###..", "#######", "..###..", ".#.#.#.", "#..#..#"],
	&"idle": ["....###", ".....#.", "....###", "###....", ".#.....", "#......", "###...."],
}
## Shown for anything that has no picture.
const MISSING_ROWS: PackedStringArray = [".#####.", "##...##", "....##.", "...##..", "...#...", ".......", "...#..."]
const MISSING_COLOR: Color = Color(0.65, 0.64, 0.6)

static var _cache: Dictionary[String, Texture2D] = {}


## The icon of building [param kind] (a BuildingCatalog kind).
static func building(kind: int, scale: int = SCALE) -> Texture2D:
	if kind < 0 or kind >= BuildingCatalog.GLYPHS.size():
		return missing(scale)
	var key: String = "building/%d/%d" % [kind, scale]
	if not _cache.has(key):
		_cache[key] = _upscaled(glyph_image(BuildingCatalog.GLYPHS[kind], BuildingCatalog.COLORS[kind]), scale)
	return _cache[key]


## The icon of resource [param resource] (a ResourceCatalog id).
static func resource(resource_id: int, scale: int = SCALE) -> Texture2D:
	if resource_id < 0 or resource_id >= RESOURCE_ROWS.size() or resource_id >= ResourceCatalog.count():
		return missing(scale)
	var key: String = "resource/%d/%d" % [resource_id, scale]
	if not _cache.has(key):
		_cache[key] = _upscaled(rows_image(RESOURCE_ROWS[resource_id], ResourceCatalog.COLORS[resource_id]), scale)
	return _cache[key]


## A control symbol (a SYMBOL_ROWS key) in [param color] (white by default, for buttons).
static func symbol(symbol_name: StringName, scale: int = 2, color: Color = Color.WHITE) -> Texture2D:
	if not SYMBOL_ROWS.has(symbol_name):
		return missing(scale)
	var key: String = "symbol/%s/%d/%s" % [symbol_name, scale, color.to_html()]
	if not _cache.has(key):
		_cache[key] = _upscaled(rows_image(SYMBOL_ROWS[symbol_name], color), scale)
	return _cache[key]


## The icon of a build-bar tool: a building kind or BuildController.TOOL_WALL / TOOL_MARK.
static func tool(tool_id: int, scale: int = SCALE) -> Texture2D:
	if TOOL_ROWS.has(tool_id):
		var key: String = "tool/%d/%d" % [tool_id, scale]
		if not _cache.has(key):
			_cache[key] = _upscaled(rows_image(TOOL_ROWS[tool_id], TOOL_COLORS[tool_id]), scale)
		return _cache[key]
	return building(tool_id, scale)


## An enemy as the map draws it: a round body in [param color] with a darker rim, centered in a
## square of [param box] pixels. The map's bodies are 1-15 px, too small to read as icons, so
## the body is drawn THUMB_GROWTH px bigger (still in size order) and capped at the box.
static func enemy(size: int, color: Color, box: int = 11, scale: int = SCALE) -> Texture2D:
	size = clampi(size + THUMB_GROWTH, 1, box)
	var key: String = "enemy/%d/%s/%d/%d" % [size, color.to_html(), box, scale]
	if not _cache.has(key):
		var image: Image = Image.create_empty(box, box, false, Image.FORMAT_RGBA8)
		var center: float = box * 0.5
		var radius: float = size * 0.5
		for y: int in box:
			for x: int in box:
				var distance: float = Vector2(x + 0.5 - center, y + 0.5 - center).length()
				if distance <= radius:
					var rim: bool = size >= 3 and distance > radius - 1.0
					image.set_pixel(x, y, color.darkened(0.45) if rim else color)
		_cache[key] = _upscaled(image, scale)
	return _cache[key]


static func missing(scale: int = SCALE) -> Texture2D:
	var key: String = "missing/%d" % scale
	if not _cache.has(key):
		_cache[key] = _upscaled(rows_image(MISSING_ROWS, MISSING_COLOR), scale)
	return _cache[key]


## A 5x5 glyph (bit y * 5 + x lit) in [param color]; unlit pixels are the color shaded.
static func glyph_image(mask: int, color: Color) -> Image:
	var image: Image = Image.create_empty(5, 5, false, Image.FORMAT_RGBA8)
	var shade: Color = Color(color * GLYPH_SHADE, 1.0)
	for y: int in 5:
		for x: int in 5:
			image.set_pixel(x, y, color if mask & (1 << (y * 5 + x)) else shade)
	return image


## A picture from text rows: '#' is [param color], '+' the color shaded, anything else empty.
## Rows may differ in length; the image is as wide as the longest.
static func rows_image(rows: PackedStringArray, color: Color) -> Image:
	var width: int = 1
	for row: String in rows:
		width = maxi(width, row.length())
	var image: Image = Image.create_empty(width, maxi(rows.size(), 1), false, Image.FORMAT_RGBA8)
	var shade: Color = color.darkened(0.4)
	for y: int in rows.size():
		for x: int in rows[y].length():
			match rows[y][x]:
				"#":
					image.set_pixel(x, y, color)
				"+":
					image.set_pixel(x, y, shade)
	return image


static func _upscaled(image: Image, scale: int) -> Texture2D:
	if scale > 1:
		image.resize(image.get_width() * scale, image.get_height() * scale, Image.INTERPOLATE_NEAREST)
	return ImageTexture.create_from_image(image)
