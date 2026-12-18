class_name EnemyCard
extends PanelContainer
## The card of an enemy the player clicked: what it is, its HP as it fights on (main follows it
## through the world probe and feeds the card each tick), what it does and what hurts it. Closed
## by its X button or Esc (Hud); "Killed" stays until then.

## The player closed the card.
signal closed

@onready var icon: TextureRect = %Icon
@onready var title_label: Label = %TitleLabel
@onready var status_label: Label = %StatusLabel
@onready var close_button: Button = %CloseButton
@onready var health: MeterRow = %Health
@onready var body_label: Label = %BodyLabel
@onready var description_label: Label = %DescriptionLabel


func _ready() -> void:
	hide()
	close_button.icon = UiIcons.symbol(&"close")
	close_button.pressed.connect(close)


## Shows [param text] (WorldText.enemy) with [param hp] of [param max_hp] and the kind's
## [param description]; [param enemy_icon] is its body.
func show_enemy(text: Dictionary, enemy_icon: Texture2D, hp: float, max_hp: float, description: String) -> void:
	icon.texture = enemy_icon
	title_label.text = text["title"]
	status_label.text = text["status"]
	status_label.visible = text["status"] != ""
	health.visible = hp > 0.0 and max_hp > 0.0
	if health.visible:
		health.show_meter("Health", hp, max_hp, "%d / %d" % [ceili(hp), ceili(max_hp)])
	var lines: PackedStringArray = text["lines"]
	body_label.text = "\n".join(lines.slice(1) if health.visible else lines) # HP is the meter.
	body_label.visible = body_label.text != ""
	description_label.text = description
	description_label.visible = description != ""
	show()


func close() -> void:
	if visible:
		hide()
		closed.emit()
