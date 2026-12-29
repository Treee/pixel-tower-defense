# FloatingHud

`game/ui/hud/floating_hud.gd` · extends `Control`

The floating HUD: separate modules anchored to the screen's corners and edges, with the world showing between them. Core and resources top left with the milestone tracker and the alert strip under them, the wave carousel top center with the time controls and the milestone pop-up centered under it, the minimap bottom left, the hint line and quickbar bottom center. Bottom right a column that grows upward: the selection inspector on top, then an open drawer (upgrades, resources or overlays), then the management grid. Under everything, the exception overlay (markers over buildings in trouble, arrows to threats off screen); over everything, the cursor tooltip. It only holds the modules; Hud talks to them.

## Properties

- `@onready core_resources: CoreResources = %CoreResources`
- `@onready wave_carousel: WaveCarousel = %WaveCarousel`
- `@onready milestone_tracker: MilestoneTracker = %MilestoneTracker`
- `@onready milestone_popup: MilestonePopup = %MilestonePopup`
- `@onready alert_strip: AlertStrip = %AlertStrip`
- `@onready exception_overlay: ExceptionOverlay = %ExceptionOverlay`
- `@onready time_module: TimeModule = %TimeModule`
- `@onready hint_label: Label = %HintLabel`
- `@onready quickbar: Quickbar = %Quickbar`
- `@onready inspector: Inspector = %Inspector`
- `@onready enemy_card: EnemyCard = $RightColumn/EnemyCard`
- `@onready cursor_tooltip: CursorTooltip = %CursorTooltip`
- `@onready upgrade_drawer: UpgradeDrawer = %UpgradeDrawer`
- `@onready resource_drawer: ResourceDrawer = %ResourceDrawer`
- `@onready overlay_drawer: OverlayDrawer = %OverlayDrawer`
- `@onready management_grid: ManagementGrid = %ManagementGrid`
- `@onready minimap: Minimap = %Minimap`
- `@onready bottom_center: VBoxContainer = $BottomCenter`
- `@onready top_center: VBoxContainer = $TopCenter`

## Constants

- `GAP: float = 8.0`: Least room between the quickbar block and the management grid.

## Private methods

`_ready`, `_fit_top`, `_fit_arrows`, `_fit_bottom`

## In scenes and resources

- `game/ui/hud/floating_hud.tscn` node `.` (Control)

## Uses

[AlertStrip](AlertStrip.md), [CoreResources](CoreResources.md), [CursorTooltip](CursorTooltip.md), [EnemyCard](EnemyCard.md), [ExceptionOverlay](ExceptionOverlay.md), [Inspector](Inspector.md), [ManagementGrid](ManagementGrid.md), [MilestonePopup](MilestonePopup.md), [MilestoneTracker](MilestoneTracker.md), [Minimap](Minimap.md), [OverlayDrawer](OverlayDrawer.md), [Quickbar](Quickbar.md), [ResourceDrawer](ResourceDrawer.md), [TimeModule](TimeModule.md), [UpgradeDrawer](UpgradeDrawer.md), [WaveCarousel](WaveCarousel.md)

## Used by

[Hud](Hud.md)
