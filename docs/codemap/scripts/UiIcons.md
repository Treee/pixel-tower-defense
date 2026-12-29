# UiIcons

`game/ui/ui_icons.gd` · extends `RefCounted`

Pixel icons for the UI, made in code (the project has no art files). Buildings use the same 5x5 glyphs the GPU draws their bodies with (BuildingCatalog.GLYPHS), so a button looks like the building on the map. Resources and tools are small pictures written as text rows ('#' lit, '+' shade, anything else empty); content without a picture gets the missing icon, so new or modded entries never break the UI. Icons are scaled up with nearest-neighbor here, so they stay crisp whatever the control's texture filter is. Results are cached.

## Constants

- `SCALE: int = 3`: Default upscale: 5x5 glyphs become 15 px, 7x7 pictures 21 px.
- `THUMB_GROWTH: int = 3`: Enemy thumbnails draw bodies this many pixels bigger than on the map (see enemy()).
- `GLYPH_SHADE: float = 0.3`: Unlit glyph pixels: the kind's color at this brightness, as on the map.
- `RESOURCE_ROWS: Array[PackedStringArray]`: Pictures for the resources, by ResourceCatalog id (7x7).
- `TOOL_ROWS: Dictionary[int, PackedStringArray]`: Pictures for the non-building tools (7x7).
- `SYMBOL_ROWS: Dictionary[StringName, PackedStringArray]`: Control symbols, drawn white so a Button's theme icon colors tint them (hover, pressed, disabled).
- `MISSING_ROWS: PackedStringArray`: Shown for anything that has no picture.

Also: `TOOL_COLORS: Dictionary[int, Color]`, `MISSING_COLOR: Color = Color(0.65, 0.64, 0.6)`

## Methods

- `static building(kind: int, scale: int = SCALE) -> Texture2D`: The icon of building *kind* (a BuildingCatalog kind).
- `static resource(resource_id: int, scale: int = SCALE) -> Texture2D`: The icon of resource *resource* (a ResourceCatalog id).
- `static symbol(symbol_name: StringName, scale: int = 2, color: Color = Color.WHITE) -> Texture2D`: A control symbol (a SYMBOL_ROWS key) in *color* (white by default, for buttons).
- `static tool(tool_id: int, scale: int = SCALE) -> Texture2D`: The icon of a build-bar tool: a building kind or BuildController.TOOL_WALL / TOOL_MARK.
- `static enemy(size: int, color: Color, box: int = 11, scale: int = SCALE) -> Texture2D`: An enemy as the map draws it: a round body in *color* with a darker rim, centered in a square of *box* pixels. The map's bodies are 1-15 px, too small to read as icons, so the body is drawn THUMB_GROWTH px bigger (still in size order) and capped at the box.
- `static missing(scale: int = SCALE) -> Texture2D`
- `static glyph_image(mask: int, color: Color) -> Image`: A 5x5 glyph (bit y * 5 + x lit) in *color*; unlit pixels are the color shaded.
- `static rows_image(rows: PackedStringArray, color: Color) -> Image`: A picture from text rows: '#' is *color*, '+' the color shaded, anything else empty. Rows may differ in length; the image is as wide as the longest.

## Private methods

`_upscaled`

## Uses

[BuildController](BuildController.md), [BuildingCatalog](BuildingCatalog.md), [ResourceCatalog](ResourceCatalog.md)

## Used by

[AlertStrip](AlertStrip.md), [BuildCatalog](BuildCatalog.md), [CoreResources](CoreResources.md), [CursorTooltip](CursorTooltip.md), [EnemyCard](EnemyCard.md), [ExceptionOverlay](ExceptionOverlay.md), [Inspector](Inspector.md), [Main](Main.md), [ManagementGrid](ManagementGrid.md), [MilestoneTracker](MilestoneTracker.md), [OverlayDrawer](OverlayDrawer.md), [ResourceDrawer](ResourceDrawer.md), [SettingsWindow](SettingsWindow.md), [StatisticsWindow](StatisticsWindow.md), [TechRow](TechRow.md), [TechWindow](TechWindow.md), [TimeModule](TimeModule.md), [UiContent](UiContent.md), [UpgradeDrawer](UpgradeDrawer.md), [WaveTile](WaveTile.md)

## Tested by

[test_alerts](test_alerts.md), [test_ui_foundation](test_ui_foundation.md)
