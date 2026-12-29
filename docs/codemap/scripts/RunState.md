# RunState

`game/run_state.gd` · extends `Node`

The current run's progress: the resources the player holds (see ResourceCatalog, each up to a storage cap), upgrade levels and core health. Others read and change it through these methods and listen to its signals.

## Signals

- `resource_changed(resource: int, amount: int)`
- `resource_flowed(resource: int, source: String, amount: int)`: *amount* of *resource* came in (positive) or went out (negative) because of *source* (e.g. "Salvage", "Upgrades"). Income past the cap comes in, then goes out again as LOST, so the flows always add up to the change in the amount held.
- `core_hp_changed(hp: int, max_hp: int)`
- `core_destroyed`
- `upgrade_changed(track: int, level: int)`: An upgrade track (an UpgradeCatalog id) reached *level* (also sent for every track, at level 0, when a run starts).

## Properties

- `@export start_rubble: int = 300`
- `@export core_max_hp: int = 100`
- `income_scale: float = 1.0`: What the tech tree multiplies income from pickups by (see `earn()`).
- `core_hp: int = 0`

## Constants

- `LOST: String = "Lost: store full"`: The flow source for income lost because the store was full.
- `TECH: String = "Economy tech"`: The flow source for the Economy track's part of what is picked up.
- `HEAD_START: String = "Head start"`: The flow source for what a run that skips waves starts with.

Also: `OTHER: String = "Other"`

## Methods

- `reset() -> void`: Starts a fresh run and announces the starting values.
- `unlock_all() -> void`: Cheat for tests and playtests (user, 2026-12-18: tests check behavior, so every turret must be usable): unlocks every turret kind without paying.
- `unlock(kind: int) -> bool`: Unlocks turret *kind* without paying (a milestone made it free); returns whether it was still locked.
- `upgrade_level(track: int) -> int`
- `upgrade_cost(track: int) -> int`: What the next level of *track* costs, in UpgradeCatalog.currency(track).
- `can_buy_upgrade(track: int) -> bool`: Whether the next level of *track* is for sale now: not maxed, its turret unlocked (combat tracks), and affordable.
- `needs_storage(track: int) -> bool`: Whether the next level of *track* costs more than the core can hold of its currency, so the matching storage upgrade has to come first.
- `is_unlocked(kind: int) -> bool`: Whether building *kind* (a BuildingCatalog kind) is allowed: the gun and utility buildings always; the other turrets once unlocked.
- `buy_upgrade(track: int) -> bool`: Buys the next level of *track* if possible; returns whether it did.
- `amount_of(resource: int) -> int`
- `capacity_of(resource: int) -> int`: Most of *resource* the core holds (raised by its storage upgrade).
- `room_for(resource: int) -> int`: Room left before *resource* reaches its cap.
- `can_afford(cost: int, resource: int = ResourceCatalog.RUBBLE) -> bool`
- `spend(cost: int, resource: int = ResourceCatalog.RUBBLE, source: String = OTHER) -> bool`: Spends *cost* of *resource* on *source* if there is enough; returns whether it did.
- `add(resource: int, amount: int, source: String = OTHER) -> int`: Adds *amount* of *resource* from *source*, up to the cap; the rest is lost. Returns how much was kept.
- `earn(resource: int, amount: int, source: String) -> void`: Adds *amount* picked up, plus the tech tree's bonus on it (its own source, so the piles themselves are still counted once).
- `grant_head_start(resource: int, amount: int) -> void`: Gives a run that skips waves *amount* of *resource* to begin with. It may go past the cap; nothing more comes in until it is spent below it.
- `damage_core(amount: int) -> void`
- `repair_core(delta: float) -> void`: Repairs the core for *delta* seconds at its Core repair level (bought with essence; slow on purpose). Partial HP carry over between calls. A destroyed core stays destroyed.
- `heal_core() -> void`: Restores the core to full HP (debug cheat). A destroyed core stays destroyed.

## In scenes and resources

- `game/main.tscn` node `RunState` (Node)

## Uses

[BuildingCatalog](BuildingCatalog.md), [ResourceCatalog](ResourceCatalog.md), [UpgradeCatalog](UpgradeCatalog.md)

## Used by

[BotPlayer](BotPlayer.md), [BuildController](BuildController.md), [Buildings](Buildings.md), [CoreResources](CoreResources.md), [Main](Main.md), [PlayerActions](PlayerActions.md), [UpgradeDrawer](UpgradeDrawer.md)

## Tested by

[ScenarioTest](ScenarioTest.md), [test_alerts](test_alerts.md), [test_bot](test_bot.md), [test_building_damage](test_building_damage.md), [test_debug_panel](test_debug_panel.md), [test_extractor](test_extractor.md), [test_floating_hud](test_floating_hud.md), [test_inspector](test_inspector.md), [test_management](test_management.md), [test_milestones](test_milestones.md), [test_nests](test_nests.md), [test_phase5](test_phase5.md), [test_refinery](test_refinery.md), [test_run_state](test_run_state.md), [test_supply](test_supply.md), [test_tech_tree](test_tech_tree.md), [test_turret_levels](test_turret_levels.md), [test_upgrades](test_upgrades.md)
