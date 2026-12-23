# Inspector

`game/ui/hud/inspector.gd` · extends `PanelContainer`

The selection inspector above the management grid. One building (or the core): icon, name, status, meters (health when damaged, ammo, build progress, stores, XP), stats, and the controls the building has (a relay's supply order, the core's overdrive, a refinery's element), then Relocate and Sell. Several buildings: a button per kind with its count (click to keep only that kind), the trouble among them, Relocate, and Sell with a second click to confirm. Everything is composed from BuildingInfo's capability flags; nothing here knows building kinds.

## Signals

- `supply_mode_toggled(relay: int)`
- `connection_moved(relay: int, id: int, step: int)`: Connection *id* of *relay* moved *step* places in the serving order.
- `overdrive_toggled`
- `element_chosen(slot: int, element: int)`: The player picked *element* (ElementCatalog id) for the refinery in *slot*.
- `relocate_pressed`
- `sell_pressed`
- `narrow_pressed(kind: int)`: Keep only the selected buildings of *kind*.
- `close_pressed`

## Properties

- `@onready icon: TextureRect = %Icon`
- `@onready title_label: Label = %TitleLabel`
- `@onready status_label: Label = %StatusLabel`
- `@onready close_button: Button = %CloseButton`
- `@onready description_label: Label = %DescriptionLabel`
- `@onready meters: VBoxContainer = %Meters`
- `@onready stats: StatList = %Stats`
- `@onready relay_section: VBoxContainer = %RelaySection`
- `@onready supply_button: Button = %SupplyButton`
- `@onready connections_scroll: ScrollContainer = %ConnectionsScroll`
- `@onready connections: VBoxContainer = %Connections`
- `@onready overdrive_button: Button = %OverdriveButton`
- `@onready element_row: HBoxContainer = %ElementRow`
- `@onready group_section: VBoxContainer = %GroupSection`
- `@onready group_grid: GridContainer = %GroupGrid`
- `@onready group_label: Label = %GroupLabel`
- `@onready commands: HBoxContainer = %Commands`
- `@onready relocate_button: Button = %RelocateButton`
- `@onready sell_button: Button = %SellButton`

## Constants

- `GROUP_REFRESH_MSEC: int = 250`: A group is summed at most this often (milliseconds of real time).
- `SELL_CONFIRM_MSEC: int = 3000`: How long a group's Sell waits for the confirming click.

Also: `METER_SCENE: PackedScene = preload("res://game/ui/hud/meter_row.tscn")`, `MAX_CONNECTIONS_HEIGHT: float = 150.0`, `CONNECTION_ROW_HEIGHT: float = 22.0`

## Methods

- `setup(buildings: Buildings) -> void`: Hands down where building state is read from.
- `show_selection(slots: Array[int], refund: int) -> void`: Shows *slots* (BuildController's selection; [Network.CORE] for the core), or hides for none. *refund* is what selling them would return.

## Private methods

`_ready`, `_build_element_buttons`, `_process`, `_refresh`, `_show_one`, `_show_group`, `_show_status`, `_show_meters`, `_show_connections`, `_build_connections`, `_order_button`, `_show_kinds`, `_show_sell`, `_on_sell`

## In scenes and resources

- `game/ui/hud/inspector.tscn` node `.` (PanelContainer)

## Uses

[BuildingCatalog](BuildingCatalog.md), [BuildingInfo](BuildingInfo.md), [Buildings](Buildings.md), [ElementCatalog](ElementCatalog.md), [InspectorText](InspectorText.md), [MeterRow](MeterRow.md), [SelectionSummary](SelectionSummary.md), [StatList](StatList.md), [UiIcons](UiIcons.md)

## Used by

[FloatingHud](FloatingHud.md), [Hud](Hud.md), [Main](Main.md)
