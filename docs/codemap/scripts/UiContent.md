# UiContent

`game/ui/ui_content.gd` · extends `RefCounted`

The UI's view of the game's content: resource and build-tool names, colors, icons and the rules the HUD shows them by. UI modules ask here instead of indexing the catalogs, so a later content registry (namespaced ids, mods) only changes this file.

## Constants

- `NEAR_FULL: float = 0.9`: A capped resource's gauge turns amber from this share of its cap.
- `TOOL_CATEGORIES: PackedStringArray = ["Defense", "Network", "Economy", "Tools"]`: Build-catalog categories, in the order the catalog lists them.

## Methods

- `static resource_ids() -> Array[int]`
- `static resource_name(resource: int) -> String`
- `static resource_color(resource: int) -> Color`
- `static resource_icon(resource: int, scale: int = 2) -> Texture2D`
- `static is_capped(resource: int) -> bool`: Whether *resource* has a real storage cap (one the player can raise). Others show their amount without a gauge.
- `static warns_when_full(resource: int) -> bool`: Whether a full store of *resource* is a problem worth an amber gauge: income past the cap is lost. Not for the build-power pool, which only stops making power when full.
- `static tool_category(tool_id: int) -> String`: The catalog category of *tool_id* (one of TOOL_CATEGORIES).
- `static tool_ids() -> Array[int]`: The build tools in key order (the number keys 1-9, 0).
- `static tool_name(tool_id: int) -> String`
- `static tool_icon(tool_id: int, scale: int = 4) -> Texture2D`
- `static is_building(tool_id: int) -> bool`: Whether *tool_id* places a building (with a rubble price and a build-power cost).
- `static tool_description(tool_id: int, price: int, locked: bool) -> String`: The hover text of a tool: what it does and what it costs. *price*: its rubble price now (a generator's rises).
- `static milestone_reward(milestone: MilestoneCatalog.Milestone) -> String`: What *milestone* gives, e.g. "Drill unlocked for good".
- `static milestone_icon(milestone: MilestoneCatalog.Milestone, scale: int = 2) -> Texture2D`
- `static grouped_number(value: int) -> String`: A whole number with its thousands apart: 1234567 -> "1,234,567".
- `static short_number(value: float) -> String`: A big number in short: 1250 -> "1.2k", 3e6 -> "3M". Rounded down, so a goal never looks reached before it is.

## Uses

[BuildController](BuildController.md), [BuildingCatalog](BuildingCatalog.md), [MilestoneCatalog](MilestoneCatalog.md), [ResourceCatalog](ResourceCatalog.md), [UiIcons](UiIcons.md), [UpgradeCatalog](UpgradeCatalog.md)

## Used by

[BuildCatalog](BuildCatalog.md), [CoreResources](CoreResources.md), [Hud](Hud.md), [MilestonePopup](MilestonePopup.md), [MilestoneTracker](MilestoneTracker.md), [Quickbar](Quickbar.md), [QuickbarLayout](QuickbarLayout.md), [QuickbarSlot](QuickbarSlot.md), [ResourceDrawer](ResourceDrawer.md), [ResourceGauge](ResourceGauge.md), [ResourceRow](ResourceRow.md), [StatisticsWindow](StatisticsWindow.md), [TechRow](TechRow.md), [TechWindow](TechWindow.md), [UiPreferences](UiPreferences.md), [UpgradeRow](UpgradeRow.md)

## Tested by

[test_floating_hud](test_floating_hud.md), [test_milestones](test_milestones.md), [test_phase5](test_phase5.md)
