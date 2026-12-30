class_name CursorTooltip
extends PanelContainer
## A small panel next to the mouse: what a hovered building is doing (no controls), or what
## placing or relocating right now would cost and why spots are refused. Sits below and right
## of the cursor, flips to the other side near the screen's edges and never leaves the screen.
## Shown only while the inspect action (right mouse button) is held, so it never covers the view
## otherwise; a shorter press is a click (BuildController.INSPECT_HOLD_MSEC).
## Hud feeds it; the placement text wins over the hover. Under it, one line from the shown map
## overlay (OverlayLayer.value_at), when there is one.

## Gap between the cursor and the panel, in HUD pixels.
const OFFSET: Vector2 = Vector2(18, 18)
const MARGIN: float = 4.0

var _buildings: Buildings
var _hovered: int = BuildingLayout.NO_BUILDING
var _placement: Dictionary = {}
# What lies under the cursor when it isn't a building (WorldText: ground, an enemy, a den),
# with its icon; empty = nothing to show.
var _world: Dictionary = {}
var _world_icon: Texture2D
# The shown overlay's line for the spot under the cursor; "" = none.
var _overlay_text: String = ""
# Mouse position in viewport pixels from the last mouse event (as BuildController does: the OS
# cursor can be elsewhere, e.g. in MCP playtests).
var _mouse_screen: Vector2 = Vector2.ZERO
# When the inspect button went down (Time.get_ticks_msec, so it works while paused); -1 = it is up.
var _pressed_msec: int = -1

@onready var icon: TextureRect = %Icon
@onready var title_label: Label = %TitleLabel
@onready var status_label: Label = %StatusLabel
@onready var body_label: Label = %BodyLabel
@onready var overlay_label: Label = %OverlayLabel


func _ready() -> void:
	hide()


func setup(buildings: Buildings) -> void:
	_buildings = buildings


func show_hover(slot: int) -> void:
	_hovered = slot


func show_placement(preview: Dictionary) -> void:
	_placement = preview


## Shows [param text] (a WorldText dictionary) when no building is hovered and nothing is being
## placed; an empty one hides it.
func show_world(text: Dictionary, world_icon: Texture2D) -> void:
	_world = text
	_world_icon = world_icon


## The shown overlay's line for the spot under the cursor ("" for none), added under whatever
## the tooltip shows.
func show_overlay_value(text: String) -> void:
	_overlay_text = text


func _input(event: InputEvent) -> void:
	var mouse: InputEventMouse = event as InputEventMouse
	if mouse != null:
		_mouse_screen = mouse.position # Only noted; the event goes on as usual.
	if event.is_action_pressed(&"inspect"):
		_pressed_msec = Time.get_ticks_msec()
	elif event.is_action_released(&"inspect"):
		_let_go()


func _notification(what: int) -> void:
	# The release goes to another window after switching away, so it would stay up.
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_let_go()


func _let_go() -> void:
	_pressed_msec = -1
	hide()


func _process(_delta: float) -> void:
	if not BuildController.is_inspect_hold(_pressed_msec):
		hide()
		return
	icon.visible = true # The world text may hide it (ground has no icon).
	if not _placement.is_empty():
		_show_placement()
	elif _hovered != BuildingLayout.NO_BUILDING and _buildings != null:
		_show_building(_buildings.info(_hovered))
	elif not _world.is_empty():
		icon.texture = _world_icon
		icon.visible = _world_icon != null
		title_label.text = _world["title"]
		_show_status(_world["status"], _world["severity"])
		_show_body(_world["lines"])
		show()
	else:
		hide()
		return
	if visible:
		_show_overlay()
	_follow_mouse()


func _show_building(info: BuildingInfo) -> void:
	if info == null:
		hide()
		return
	icon.texture = UiIcons.symbol(&"core") if info.is_core else UiIcons.building(info.kind, 2)
	title_label.text = info.title
	_show_status(info.status(), info.severity())
	_show_body(InspectorText.hover_lines(info))
	show()


func _show_placement() -> void:
	var text: Array = InspectorText.placement(_placement)
	var kind: int = _placement.get("kind", -1)
	icon.texture = UiIcons.building(kind, 2) if kind >= 0 else UiIcons.symbol(&"build", 2)
	title_label.text = text[0]
	var lines: PackedStringArray = text[1]
	var severity: BuildingInfo.Severity = text[2]
	var plain: int = text[3]
	if severity == BuildingInfo.Severity.OK:
		status_label.hide()
		_show_body(lines)
	else:
		# The plain lines (cost, or "can't put down") stay plain; the rest read as the status.
		_show_body(lines.slice(0, plain))
		_show_status("\n".join(lines.slice(plain)), severity)
	show()


func _show_overlay() -> void:
	overlay_label.text = _overlay_text
	overlay_label.visible = _overlay_text != ""
	overlay_label.add_theme_color_override(&"font_color", get_theme_color(&"selection", &"UiTokens"))


func _show_status(text: String, severity: BuildingInfo.Severity) -> void:
	status_label.text = text
	status_label.visible = text != ""
	var token: StringName = [&"secondary_text", &"warning", &"danger"][severity]
	status_label.add_theme_color_override(&"font_color", get_theme_color(token, &"UiTokens"))


func _show_body(lines: PackedStringArray) -> void:
	body_label.text = "\n".join(lines)
	body_label.visible = not lines.is_empty()


# Below right of the cursor; flipped left or up where it would leave the screen, then clamped.
func _follow_mouse() -> void:
	reset_size()
	var parent: Control = get_parent_control()
	var area: Vector2 = parent.size if parent != null else get_viewport_rect().size
	var to_local: Transform2D = parent.get_global_transform_with_canvas().affine_inverse() if parent != null \
		else Transform2D.IDENTITY
	var mouse: Vector2 = to_local * _mouse_screen
	var at: Vector2 = mouse + OFFSET
	if at.x + size.x > area.x - MARGIN:
		at.x = mouse.x - OFFSET.x - size.x
	if at.y + size.y > area.y - MARGIN:
		at.y = mouse.y - OFFSET.y - size.y
	position = at.clamp(Vector2(MARGIN, MARGIN), (area - size - Vector2(MARGIN, MARGIN)).max(Vector2(MARGIN, MARGIN)))
