class_name BotLayer
extends OverlayLayer
## The bot's view (developer layer): the fighting heat it reads its fronts from, the piles it
## sends transmitters to, its fronts, its expedition target and where it last built. BotPlayer
## draws them (BotPlayer.draw_marks); this layer only shows them.

var _bot: BotPlayer


func _init(bot: BotPlayer = null) -> void:
	id = &"bot"
	title = "Bot fronts"
	hint = "What the bot reacts to. Shown while the bot plays (B)."
	dev = true
	refresh_seconds = 0.1 # Marks are redrawn at each refresh; 0.1 s keeps the build flash smooth enough.
	_bot = bot
	legend_low = "a few hits"
	legend_high = "hottest"
	use_palette(OverlayPalette.preset())
	keys = [
		{color = BotPlayer.FRONT_COLOR, text = "Fronts: line from the core, turret area"},
		{color = BotPlayer.DROP_COLOR, text = "Piles it sends transmitters to"},
		{color = BotPlayer.EXPEDITION_COLOR, text = "Expedition target and strike range"},
	]


func use_palette(palette: OverlayPalette) -> void:
	ramp = palette.good_to_bad
	if _bot != null:
		_bot.heat_ramp = ramp


func draw_marks(canvas: CanvasItem) -> void:
	if _bot != null:
		_bot.draw_marks(canvas)
