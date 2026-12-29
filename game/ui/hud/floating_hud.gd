class_name FloatingHud
extends Control
## The floating HUD: separate modules anchored to the screen's corners and edges, with the
## world showing between them. Core and resources top left with the milestone tracker and the alert
## strip under them, the wave carousel top center with the time controls and the milestone pop-up
## centered under it, the minimap bottom left, the hint line and quickbar bottom center. Bottom right a column that grows upward:
## the selection inspector on top, then an open drawer (upgrades, resources or overlays), then the
## management grid. Under everything, the exception overlay (markers over buildings in trouble,
## arrows to threats off screen); over everything, the cursor tooltip. It only holds the modules; Hud talks
## to them.

## Least room between the quickbar block and the management grid.
const GAP: float = 8.0

@onready var core_resources: CoreResources = %CoreResources
@onready var wave_carousel: WaveCarousel = %WaveCarousel
@onready var milestone_tracker: MilestoneTracker = %MilestoneTracker
@onready var milestone_popup: MilestonePopup = %MilestonePopup
@onready var alert_strip: AlertStrip = %AlertStrip
@onready var exception_overlay: ExceptionOverlay = %ExceptionOverlay
@onready var time_module: TimeModule = %TimeModule
@onready var hint_label: Label = %HintLabel
@onready var quickbar: Quickbar = %Quickbar
@onready var inspector: Inspector = %Inspector
@onready var enemy_card: EnemyCard = $RightColumn/EnemyCard
@onready var cursor_tooltip: CursorTooltip = %CursorTooltip
@onready var upgrade_drawer: UpgradeDrawer = %UpgradeDrawer
@onready var resource_drawer: ResourceDrawer = %ResourceDrawer
@onready var overlay_drawer: OverlayDrawer = %OverlayDrawer
@onready var management_grid: ManagementGrid = %ManagementGrid
@onready var minimap: Minimap = %Minimap
@onready var bottom_center: VBoxContainer = $BottomCenter
@onready var top_center: VBoxContainer = $TopCenter


func _ready() -> void:
	resized.connect(_fit_bottom.call_deferred)
	bottom_center.resized.connect(_fit_bottom.call_deferred)
	management_grid.resized.connect(_fit_bottom.call_deferred)
	minimap.resized.connect(_fit_bottom.call_deferred)
	_fit_bottom.call_deferred()
	resized.connect(_fit_top.call_deferred)
	core_resources.resized.connect(_fit_top.call_deferred)
	milestone_tracker.resized.connect(_fit_top.call_deferred)
	top_center.resized.connect(_fit_arrows.call_deferred)
	_fit_top.call_deferred()


## Gives the wave carousel the room beside the top-left modules (it stays centered, so that
## side counts twice).
func _fit_top() -> void:
	var left: float = GAP + maxf(maxf(core_resources.size.x, milestone_tracker.size.x), alert_strip.icons.size.x)
	wave_carousel.fit_width(size.x - 2.0 * (left + GAP))
	_fit_arrows()


# Edge arrows go between the top modules and the quickbar, so none of them hides an arrow.
func _fit_arrows() -> void:
	var top: float = top_center.position.y + top_center.size.y + GAP
	var bottom: float = minf(bottom_center.position.y, minimap.position.y) - GAP
	exception_overlay.arrow_area = Rect2(GAP, top, size.x - 2.0 * GAP, maxf(bottom - top, 1.0))


## Keeps the quickbar centered, but moves it aside where a narrow screen (or a large interface
## size) would put it under the management grid or the minimap (the grid wins when both press).
func _fit_bottom() -> void:
	var width: float = bottom_center.size.x
	var grid_left: float = size.x - GAP - management_grid.size.x
	var x: float = (size.x - width) * 0.5
	x = minf(x, grid_left - GAP - width)
	bottom_center.position.x = maxf(x, minimap.position.x + minimap.size.x + GAP)
	if bottom_center.position.x + width > grid_left - GAP:
		bottom_center.position.x = maxf(x, GAP)
	_fit_arrows()
