class_name MapTools
extends ScrollContainer
## The debug panel's Map tab: generator settings for a new map (layout, seed, sizes), presets
## of them, the paint brush, and saved maps. Only signals; main restarts the run on the new
## map, switches the brush and saves or loads maps.

## Start a new run on a map made from [param terrain], [param map_seed] and [param hollow].
signal new_map_requested(terrain: TerrainSettings, map_seed: int, hollow: float)
## The brush was switched on or off, or its material or size changed. [param material] is
## the PixelMaterial id plus any pile units × 256, with the force bit (paints over bedrock).
signal paint_changed(on: bool, material: int, radius: int)
## Save the current world to [param path] / start a new run on the map saved there.
signal map_save_requested(path: String)
signal map_load_requested(path: String)

## The underground world's entry in LAYOUTS (TerrainSettings.caves) and the surface world's
## (TerrainSettings.surface_biomes).
const CAVES: int = -1
const SURFACE: int = -2
## Layouts: [label, tunnel count] (0 tunnels = Open: no cocoon; CAVES = the underground world;
## SURFACE = the surface world with biomes).
const LAYOUTS: Array[Array] = [
	["Surface with biomes", SURFACE], ["Open (no cocoon, no safe spot)", 0], ["Cocoon, 1 tunnel", 1],
	["Cocoon, 2 tunnels", 2], ["Cocoon, 3 tunnels", 3], ["Cocoon, 4 tunnels", 4], ["Underground caves", CAVES],
]
## Brush materials: [label, material value]. Piles carry their units in bits 8-15, acid its life.
const MATERIALS: Array[Array] = [
	["Bedrock (indestructible)", PixelMaterial.BEDROCK], ["Stone", PixelMaterial.STONE],
	["Soft dirt", PixelMaterial.STONE | (PixelMaterial.HARD_DIRT << PixelMaterial.HARDNESS_SHIFT)],
	["Hard rock", PixelMaterial.STONE | (PixelMaterial.HARD_ROCK << PixelMaterial.HARDNESS_SHIFT)],
	["Ore", PixelMaterial.ORE], ["Dig out (empty)", PixelMaterial.EMPTY],
	["Water", PixelMaterial.WATER], ["Wall", PixelMaterial.WALL], ["Grass", PixelMaterial.GRASS],
	["Rubble pile (50)", PixelMaterial.RUBBLE + 50 * 256], ["Ore bits (20)", PixelMaterial.ORE_BITS + 20 * 256],
	["Fire", PixelMaterial.FIRE], ["Acid", PixelMaterial.ACID + 255 * 256],
	["Tree", PixelMaterial.WOOD], ["Dry brush", PixelMaterial.BRUSH], ["Mud", PixelMaterial.MUD],
	["Ice", PixelMaterial.ICE], ["Snow", PixelMaterial.SNOW], ["Lava", PixelMaterial.LAVA],
]
## Paint bit: may paint over bedrock (PAINT_FORCE in common.glslinc).
const FORCE: int = 1 << 30
## Cocoon size used when switching from Open back to a cocoon layout.
const DEFAULT_COCOON: float = 0.8
const PRESET_FOLDER: String = "user://map_presets"

@onready var _layout: OptionButton = %Layout
@onready var _seed: SpinBox = %Seed
@onready var _cocoon: HSlider = %CocoonSize
@onready var _cocoon_label: Label = %CocoonLabel
@onready var _width: HSlider = %TunnelWidth
@onready var _width_label: Label = %WidthLabel
@onready var _ore: HSlider = %OreRichness
@onready var _ore_label: Label = %OreLabel
@onready var _hollow: HSlider = %Hollow
@onready var _hollow_label: Label = %HollowLabel
@onready var _preset_name: LineEdit = %PresetName
@onready var _presets: OptionButton = %Presets
@onready var _paint_on: CheckButton = %PaintOn
@onready var _material: OptionButton = %Material
@onready var _brush: HSlider = %Brush
@onready var _brush_label: Label = %BrushLabel
@onready var _map_name: LineEdit = %MapName
@onready var _maps: OptionButton = %Maps
@onready var _status: Label = %Status

var _terrain: TerrainSettings = TerrainSettings.new()


func _ready() -> void:
	for row: Array in LAYOUTS:
		_layout.add_item(row[0])
	for row: Array in MATERIALS:
		_material.add_item(row[0])
	_layout.item_selected.connect(_on_layout_selected)
	%RandomSeed.pressed.connect(func() -> void: _seed.value = randi() % 1000000)
	for slider: HSlider in [_cocoon, _width, _ore, _hollow, _brush]:
		slider.value_changed.connect(func(_value: float) -> void: _refresh_labels())
	%NewMap.pressed.connect(_on_new_map)
	%SavePreset.pressed.connect(_on_save_preset)
	%LoadPreset.pressed.connect(_on_load_preset)
	_paint_on.toggled.connect(func(_on: bool) -> void: _emit_paint())
	_material.item_selected.connect(func(_index: int) -> void: _emit_paint())
	_brush.value_changed.connect(func(_value: float) -> void: _emit_paint())
	%SaveMap.pressed.connect(_on_save_map)
	%LoadMap.pressed.connect(_on_load_map)
	visibility_changed.connect(_refresh_lists)
	_refresh_labels()


## Shows the map being played: [param terrain] (copied, so edits don't touch it), its seed
## and hollow radius.
func show_map(terrain: TerrainSettings, map_seed: int, hollow: float) -> void:
	_terrain = terrain.duplicate()
	_seed.value = map_seed
	_hollow.value = hollow
	_show_terrain()
	_refresh_lists()


## Switches the brush off (when the panel closes).
func stop_tools() -> void:
	if _paint_on.button_pressed:
		_paint_on.button_pressed = false


## Settings for a new map: the edited copy with this tab's values.
func edited_terrain() -> TerrainSettings:
	var terrain: TerrainSettings = _terrain.duplicate()
	var tunnels: int = LAYOUTS[_layout.selected][1]
	terrain.caves = tunnels == CAVES
	terrain.surface_biomes = tunnels == SURFACE
	terrain.tunnel_count = maxi(tunnels, 1)
	terrain.cocoon_size = 0.0 if tunnels <= 0 else _cocoon.value
	terrain.tunnel_width = _width.value
	terrain.ore_richness = _ore.value
	return terrain


func _show_terrain() -> void:
	var tunnels: int = 0 if _terrain.cocoon_size <= 0.0 else clampi(_terrain.tunnel_count, 1, 4)
	if _terrain.caves:
		tunnels = CAVES
	elif _terrain.surface_biomes:
		tunnels = SURFACE
	for index: int in LAYOUTS.size():
		if LAYOUTS[index][1] == tunnels:
			_layout.select(index)
	_cocoon.value = _terrain.cocoon_size if _terrain.cocoon_size > 0.0 else DEFAULT_COCOON
	_width.value = _terrain.tunnel_width
	_ore.value = _terrain.ore_richness
	_on_layout_selected(_layout.selected)
	_refresh_labels()


func _on_layout_selected(index: int) -> void:
	var cocoon: bool = LAYOUTS[index][1] > 0
	_cocoon.editable = cocoon
	_width.editable = cocoon


func _refresh_labels() -> void:
	_cocoon_label.text = "%d%%" % roundi(_cocoon.value * 100.0)
	_width_label.text = "%d px" % roundi(_width.value)
	_ore_label.text = "%.2f" % _ore.value
	_hollow_label.text = "%d px" % roundi(_hollow.value)
	_brush_label.text = "%d" % roundi(_brush.value)


func _on_new_map() -> void:
	new_map_requested.emit(edited_terrain(), int(_seed.value), _hollow.value)


func _emit_paint() -> void:
	paint_changed.emit(_paint_on.button_pressed, MATERIALS[_material.selected][1] | FORCE, roundi(_brush.value))


func _on_save_preset() -> void:
	var file_name: String = _preset_name.text.strip_edges().validate_filename()
	if file_name.is_empty():
		_status.text = "Name the preset first."
		return
	DirAccess.make_dir_recursive_absolute(PRESET_FOLDER)
	var path: String = PRESET_FOLDER.path_join(file_name + ".tres")
	var error: Error = ResourceSaver.save(edited_terrain(), path)
	_status.text = "Saved preset %s." % file_name if error == OK else "Couldn't save the preset (%s)." % error_string(error)
	_refresh_lists()


func _on_load_preset() -> void:
	if _presets.selected < 0:
		return
	var loaded: TerrainSettings = ResourceLoader.load(_presets.get_item_metadata(_presets.selected), "", ResourceLoader.CACHE_MODE_IGNORE) as TerrainSettings
	if loaded == null:
		_status.text = "That preset couldn't be read."
		return
	_terrain = loaded.duplicate()
	_show_terrain()
	_status.text = "Loaded preset %s: press New map to play it." % _presets.get_item_text(_presets.selected)


func _on_save_map() -> void:
	var file_name: String = _map_name.text.strip_edges().validate_filename()
	if file_name.is_empty():
		_status.text = "Name the map first."
		return
	map_save_requested.emit(MapFile.FOLDER.path_join("%s.%s" % [file_name, MapFile.EXTENSION]))


func _on_load_map() -> void:
	if _maps.selected >= 0:
		map_load_requested.emit(_maps.get_item_metadata(_maps.selected))


## Shows a message under the buttons (main reports saves this way).
func show_status(text: String) -> void:
	_status.text = text
	_refresh_lists()


func _refresh_lists() -> void:
	if not is_node_ready():
		return
	_fill_list(_presets, PRESET_FOLDER, "tres")
	_fill_list(_maps, MapFile.FOLDER, MapFile.EXTENSION)


static func _list_files(folder: String, extension: String) -> PackedStringArray:
	var paths: PackedStringArray = []
	if not DirAccess.dir_exists_absolute(folder):
		return paths # Nothing saved yet: the folder is made on the first save.
	for file_name: String in DirAccess.get_files_at(folder):
		if file_name.get_extension() == extension:
			paths.append(folder.path_join(file_name))
	paths.sort()
	return paths


func _fill_list(list: OptionButton, folder: String, extension: String) -> void:
	list.clear()
	for path: String in _list_files(folder, extension):
		list.add_item(path.get_file().get_basename())
		list.set_item_metadata(list.item_count - 1, path)
