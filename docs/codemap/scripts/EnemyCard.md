# EnemyCard

`game/ui/hud/enemy_card.gd` · extends `PanelContainer`

The card of an enemy the player clicked: what it is, its HP as it fights on (main follows it through the world probe and feeds the card each tick), what it does and what hurts it. Closed by its X button or Esc (Hud); "Killed" stays until then.

## Signals

- `closed`: The player closed the card.

## Properties

- `@onready icon: TextureRect = %Icon`
- `@onready title_label: Label = %TitleLabel`
- `@onready status_label: Label = %StatusLabel`
- `@onready close_button: Button = %CloseButton`
- `@onready health: MeterRow = %Health`
- `@onready body_label: Label = %BodyLabel`
- `@onready description_label: Label = %DescriptionLabel`

## Methods

- `show_enemy(text: Dictionary, enemy_icon: Texture2D, hp: float, max_hp: float, description: String) -> void`: Shows *text* (WorldText.enemy) with *hp* of *max_hp* and the kind's *description*; *enemy_icon* is its body.
- `close() -> void`

## Private methods

`_ready`

## In scenes and resources

- `game/ui/hud/enemy_card.tscn` node `.` (PanelContainer)

## Uses

[MeterRow](MeterRow.md), [UiIcons](UiIcons.md)

## Used by

[FloatingHud](FloatingHud.md), [Hud](Hud.md)
