class_name MapOverlays
extends Node2D
## The map overlays (DESIGN.md "Overlays", user 2026-12-23): holds every OverlayLayer and shows
## one at a time over the world, its field stretched over the map by the Field sprite and its
## marks drawn by this node. Which one shows: the layer the picked tool brings (a turret tool
## brings Firepower) while there is one, else the layer chosen by hand. Refreshes in real time,
## so a paused game still shows what it holds. Main adds the layers and wires the drawer.

## The shown layer changed: [param id] ("" for none); [param chosen] is the one picked by hand.
signal active_changed(id: StringName, chosen: StringName)
## The shown field picture changed: [param texture] (null for none) covers [param cell] world
## pixels a texel, drawn with [param tint]. The texture is updated in place as the field is read
## again, so this fires only when it is swapped (for the minimap).
signal field_changed(texture: Texture2D, cell: float, tint: Color)

var _layers: Array[OverlayLayer] = []
var _chosen: StringName = &""
var _tool_layer: StringName = &""
var _active: OverlayLayer
var _next_refresh_msec: int = 0

@onready var field_sprite: Sprite2D = $Field


func _ready() -> void:
	field_sprite.hide()


func add_layer(overlay: OverlayLayer) -> void:
	_layers.append(overlay)


## Gives every layer the colors of [param palette] and redraws the shown one; active_changed fires
## again, so the legend follows.
func set_palette(palette: OverlayPalette) -> void:
	for each: OverlayLayer in _layers:
		each.use_palette(palette)
	if _active != null:
		_next_refresh_msec = 0
		queue_redraw()
		active_changed.emit(_active.id, _chosen)


## The layers for the drawer: player layers, and developer ones too with [param dev].
func layers(dev: bool) -> Array[OverlayLayer]:
	return _layers.filter(func(overlay: OverlayLayer) -> bool: return dev or not overlay.dev)


func layer(id: StringName) -> OverlayLayer:
	for each: OverlayLayer in _layers:
		if each.id == id:
			return each
	return null


## The layer shown now, or null.
func active_layer() -> OverlayLayer:
	return _active


func chosen() -> StringName:
	return _chosen


## The layer picked by hand ("" for none); unknown ids count as none.
func set_chosen(id: StringName) -> void:
	_chosen = id if layer(id) != null else &""
	_apply()


## The layer the picked tool brings ("" when it brings none); it shows over the chosen one.
func set_tool_layer(id: StringName) -> void:
	_tool_layer = id if layer(id) != null else &""
	_apply()


func _apply() -> void:
	var next: OverlayLayer = layer(_tool_layer if not _tool_layer.is_empty() else _chosen)
	if next == _active:
		return
	if _active != null:
		_active.shown(false)
	_active = next
	field_sprite.hide()
	field_sprite.texture = null
	if _active != null:
		_active.shown(true)
		field_sprite.scale = Vector2.ONE * maxf(_active.cell, 1.0)
		field_sprite.modulate = _active.tint
	_next_refresh_msec = 0
	queue_redraw()
	field_changed.emit(null, 1.0, Color.WHITE)
	active_changed.emit(_active.id if _active != null else &"", _chosen)


func _process(_delta: float) -> void:
	if _active == null:
		return
	if _active.animated:
		queue_redraw()
	# Real time (delta stops with Engine.time_scale; a paused game still refreshes).
	var now: int = Time.get_ticks_msec()
	if now >= _next_refresh_msec:
		_next_refresh_msec = now + roundi(_active.refresh_seconds * 1000.0)
		refresh()
	take_built()


## Reads the active layer's field again and redraws its marks now. A layer that builds its field
## on a worker thread shows it a few frames later (take_built).
func refresh() -> void:
	if _active == null:
		return
	var cost_start: int = Time.get_ticks_usec()
	_show_field(_active.field())
	queue_redraw()
	FrameCosts.add(&"overlay", cost_start)


## Shows the picture a worker finished for the active layer, if there is one.
func take_built() -> void:
	if _active == null:
		return
	var cost_start: int = Time.get_ticks_usec()
	var image: Image = _active.built_field()
	if image != null:
		_show_field(image)
		queue_redraw()
	FrameCosts.add(&"overlay", cost_start)


func _show_field(image: Image) -> void:
	if image == null:
		return
	var texture: ImageTexture = field_sprite.texture as ImageTexture
	if texture != null and Vector2i(texture.get_size()) == image.get_size():
		texture.update(image)
	else:
		field_sprite.texture = ImageTexture.create_from_image(image)
		field_changed.emit(field_sprite.texture, field_sprite.scale.x, _active.tint)
	field_sprite.show()


func _draw() -> void:
	if _active == null:
		return
	var cost_start: int = Time.get_ticks_usec()
	_active.draw_marks(self)
	FrameCosts.add(&"overlay", cost_start)
