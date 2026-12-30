# OverlayDrawer

`game/ui/hud/overlay_drawer.gd` · extends `PanelContainer`

The overlays drawer (M or the grid's Overlays button), opening upward above the management grid like the other drawers: a button per map layer (one shows at a time; press the shown one again for none), developer layers in their own section when there are any, the shown layer's legend, and whether picking a tool shows its layer. Shows what Hud hands it and reports clicks with signals; MapOverlays does the drawing.

## Signals

- `layer_picked(id: StringName)`: The player picked a layer by hand ("" for none).
- `follow_tool_toggled(on: bool)`: The player switched "tools show their overlay" on or off.

## Properties

- `@onready close_button: Button = %CloseButton`
- `@onready player_list: VBoxContainer = %PlayerList`
- `@onready dev_label: Label = %DevLabel`
- `@onready dev_list: VBoxContainer = %DevList`
- `@onready legend: VBoxContainer = %Legend`
- `@onready legend_title: Label = %LegendTitle`
- `@onready ramp_row: HBoxContainer = %RampRow`
- `@onready ramp_low: Label = %RampLow`
- `@onready ramp_rect: TextureRect = %RampRect`
- `@onready ramp_high: Label = %RampHigh`
- `@onready keys_list: VBoxContainer = %KeysList`
- `@onready legend_hint: Label = %LegendHint`
- `@onready follow_tool_box: CheckBox = %FollowToolBox`

## Methods

- `setup(layers: Array[OverlayLayer], follow_tool: bool) -> void`: Builds a button per layer: player layers first, developer ones under their own heading.
- `open() -> void`
- `close() -> void`
- `show_active(id: StringName, chosen: StringName) -> void`: *id* is shown now ("" for none); *chosen* is the button pressed (the layer picked by hand, which a tool's layer covers while that tool is picked).

## Private methods

`_ready`, `_swatch`, `_process`, `_on_toggled`

## In scenes and resources

- `game/ui/hud/overlay_drawer.tscn` node `.` (PanelContainer)

## Uses

[OverlayLayer](OverlayLayer.md), [UiIcons](UiIcons.md)

## Used by

[FloatingHud](FloatingHud.md), [Hud](Hud.md)
