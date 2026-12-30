# BotLayer

`game/overlays/bot_layer.gd` · extends [OverlayLayer](OverlayLayer.md)

The bot's view (developer layer): the fighting heat it reads its fronts from, the piles it sends transmitters to, its fronts, its expedition target and where it last built. BotPlayer draws them (BotPlayer.draw_marks); this layer only shows them.

## Methods

- `_init(bot: BotPlayer = null) -> void`
- `use_palette(palette: OverlayPalette) -> void`
- `draw_marks(canvas: CanvasItem) -> void`

## Uses

[BotPlayer](BotPlayer.md), [OverlayLayer](OverlayLayer.md), [OverlayPalette](OverlayPalette.md)

## Used by

[Main](Main.md)
