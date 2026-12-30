# ResourceCatalog

`game/data/resource_catalog.gd` · extends `RefCounted`

The materials the player collects and spends, in display order. Tiers from DESIGN.md: rubble (common debris) → ore (dug from veins by turrets) → crystal → essence (later). Build power is made from rubble at the core and by generators, stored in the core and sent out as packets (construction and ammo). Essence comes from boss shards (wave and den bosses); it buys Core repair (user, 2026-12-22), its only use so far.

## Constants

- `BASE_CAPACITY: Array[int] = [1500, 200, 100, 99999]`: Most the core holds of each before storage upgrades; income past it is lost. Essence has no storage upgrade.

Also: `RUBBLE: int = 0`, `ORE: int = 1`, `POWER: int = 2`, `ESSENCE: int = 3`, `NAMES: Array[String] = ["Rubble", "Ore", "Power", "Essence"]`, `COLORS: Array[Color]`

## Methods

- `static count() -> int`

## Used by

[BotPlayer](BotPlayer.md), [BuildController](BuildController.md), [Buildings](Buildings.md), [Hud](Hud.md), [Main](Main.md), [PlayerActions](PlayerActions.md), [RunState](RunState.md), [ScaleBase](ScaleBase.md), [StatisticsText](StatisticsText.md), [UiContent](UiContent.md), [UiIcons](UiIcons.md), [UpgradeCatalog](UpgradeCatalog.md), [WaveLog](WaveLog.md)

## Tested by

[bench_bot_scenarios](bench_bot_scenarios.md), [ScenarioTest](ScenarioTest.md), [test_alerts](test_alerts.md), [test_bot](test_bot.md), [test_building_damage](test_building_damage.md), [test_building_scenarios](test_building_scenarios.md), [test_extractor](test_extractor.md), [test_extractor_scenarios](test_extractor_scenarios.md), [test_floating_hud](test_floating_hud.md), [test_lifetime_scenarios](test_lifetime_scenarios.md), [test_management](test_management.md), [test_milestones](test_milestones.md), [test_nests](test_nests.md), [test_perf_scenarios](test_perf_scenarios.md), [test_pickup_scenarios](test_pickup_scenarios.md), [test_pocket_scenarios](test_pocket_scenarios.md), [test_power_scenarios](test_power_scenarios.md), [test_resource_flow](test_resource_flow.md), [test_run_state](test_run_state.md), [test_supply](test_supply.md), [test_tech_tree](test_tech_tree.md), [test_ui_foundation](test_ui_foundation.md), [test_undiscovered_scenarios](test_undiscovered_scenarios.md), [test_upgrades](test_upgrades.md), [test_waves](test_waves.md)
