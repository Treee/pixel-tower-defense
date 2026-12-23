# CoreResources

`game/ui/hud/core_resources.gd` · extends `PanelContainer`

The top-left module: core integrity, then one gauge per resource (built from the content list, so new resources show up without scene edits). Hovering a row gives its details.

## Properties

- `@onready core_icon: TextureRect = %CoreIcon`
- `@onready core_bar: ProgressBar = %CoreBar`
- `@onready core_label: Label = %CoreLabel`
- `@onready resource_rows: VBoxContainer = %ResourceRows`

## Constants

- `HURT_CORE: float = 0.5`: Core bar colors: amber below this share of max HP, red below LOW_CORE.
- `TREND_SHOWN: float = 0.1`: Rate changes smaller than this (per second, each second) count as steady in the tooltip.

Also: `LOW_CORE: float = 0.25`, `GAUGE_SCENE: PackedScene = preload("res://game/ui/hud/resource_gauge.tscn")`

## Methods

- `set_core_hp(hp: int, max_hp: int) -> void`
- `set_pinned(pinned: Array[int]) -> void`: Shows only the *pinned* resources (ResourceCatalog ids).
- `show_resource(resource: int, amount: int, cap: int, sources: Dictionary, net: float, trend: float, limits: PackedStringArray) -> void`: Shows one resource: amount and gauge, and the details in its tooltip (tooltip_for).
- `static is_losing(sources: Dictionary) -> bool`: Whether income is being lost at the cap now (*sources*: name -> rate per second).
- `static tooltip_for(resource: int, amount: int, cap: int, sources: Dictionary, net: float, trend: float, limits: PackedStringArray) -> String`: A resource's details: amount / cap and its state, each source and use (*sources*: name -> rate per second, negative for uses), the net rate (velocity), whether it is rising or falling (acceleration) and the *limits*.
- `static signed(value: float) -> String`: A rate with its sign: "+1.5", "-0.3".

## Private methods

`_ready`, `_show_core_color`

## In scenes and resources

- `game/ui/hud/core_resources.tscn` node `.` (PanelContainer)

## Uses

[ResourceGauge](ResourceGauge.md), [RunState](RunState.md), [UiContent](UiContent.md), [UiIcons](UiIcons.md), [UiPreferences](UiPreferences.md)

## Used by

[FloatingHud](FloatingHud.md), [Hud](Hud.md), [ResourceRow](ResourceRow.md), [StatisticsText](StatisticsText.md)

## Tested by

[test_floating_hud](test_floating_hud.md)
