# UpgradeCatalog

`game/data/upgrade_catalog.gd` · extends `RefCounted`

Global upgrades for the current run: economy tracks are bought with rubble (Core repair with essence), combat tracks and unlocks with ore (see currency). Each track has levels; one purchase raises the level by one and applies to every building it concerns. Costs grow per level. Economy tracks come first (most add +15% per level), then three combat tracks per turret kind (damage, fire rate, range), then one-level unlocks for the turrets a run doesn't start with.

## Constants

- `TRANSMITTER_BUILD_RATE: int = 0`: The power grid's tracks (2026-12-23, DESIGN.md "Power grid"; these slots were the packet tracks): how fast transmitters build and repair in their reach,
- `REFILL_RATE: int = 1`: how fast each turret refills its magazine from the pool,
- `GENERATOR_OUTPUT: int = 2`: how much build power each generator makes,
- `CORE_BUILD_RATE: int = 4`: and how fast the core builds and repairs in its reach (Core output raises its power).
- `PICKUP_SPEED: int = 5`: How fast transmitters siphon the piles in their reach (was Grind speed, for extractors). Extractor reach and Ore yield went with the extractors (user, 2026-12-21): a transmitter's reach is its link range, and broken stone yields no ore.
- `STORE_SIZE: int = 6`: How much a transmitter's store holds before it must ship.
- `CORE_REPAIR: int = 8`: The core slowly repairs itself: STEPS HP a minute per level, bought with essence (user, 2026-12-22: an upgrade of the rare resources, always slow).
- `DEBRIS_EFFICIENCY: int = 9`: Share of a kill's rubble that drops: BASE_DEBRIS_EFFICIENCY plus its steps.
- `AMMO_EFFICIENCY: int = 10`: Shots per build power of ammo, for every turret.
- `MAGAZINE_SIZE: int = 11`: Shots every turret's magazine holds (user, 2026-12-15: mortars ran dry after a shot or two).
- `GENERATOR_DESIGN: int = 12`: Lowers how much each generator's price rises per generator owned (see generator_rise).
- `SIGHT_RANGE: int = 13`: How far buildings and the core see (fog of war; turrets only shoot what is seen).
- `MAST_HEIGHT: int = 14`: How high buildings and the core look out from, in levels (see over hills, not rock).
- `STORAGE_START: int = 15`: Storage tracks: STORAGE_START + ResourceCatalog id (the core's cap for that resource).
- `COMBAT_START: int = 18`: Combat tracks: COMBAT_START + turret kind * 3 + stat (see combat_track).
- `UNLOCK_START: int = 33`: Unlock tracks: UNLOCK_START + turret kind - 1 (railgun, mortar, pulse, flame; see unlock_track).
- `BASE_DEBRIS_EFFICIENCY: float = 0.5`: Debris efficiency before upgrades: half of a kill's rubble drops.
- `BASE_GENERATOR_RISE: float = 0.10`: Each generator costs this much more (as a share) per generator already owned, before upgrades.
- `UTILITY_GROUPS: Array[String] = ["Logistics", "Sight"]`: Economy groups listed under Utility instead (the rest of the economy stays under Economy).
- `GROUPS: Array[String]`: Economy tracks: the heading they're listed under. Combat tracks: the turret's name.
- `BASE_COSTS: Array[int]`: The first level's cost (in its currency); each further level costs COST_GROWTH times more.
- `STORAGE_GROWTH: float = 2.0`: How much each storage level multiplies the core's cap for that resource.
- `STEPS: Array[float]`: What one level adds: a share for most tracks, HP a minute for Core repair, nothing for unlocks. Storage tracks multiply instead: each level multiplies the cap by STORAGE_GROWTH, which outgrows COST_GROWTH, so saving up for any upgrade never hits a wall.
- `MAX_LEVELS: Array[int]`: Range is capped lower: it widens every turret's search, the costliest part of the GPU pass.

Also: `LINK_RANGE: int = 3`, `CORE_OUTPUT: int = 7`, `RUBBLE_STORAGE: int = 15`, `ORE_STORAGE: int = 16`, `POWER_STORAGE: int = 17`, `STAT_NAMES: Array[String] = ["Damage", "Fire rate", "Range"]`, `TAB_NAMES: Array[String] = ["Combat", "Economy", "Utility"]`, `NAMES: Array[String]`, `DESCRIPTIONS: Array[String]`, `COST_GROWTH: float = 1.6`

## Enums

- `Stat { DAMAGE, FIRE_RATE, RANGE }`: Combat stats, in the order of each turret's three tracks.
- `Tab { COMBAT, ECONOMY, UTILITY }`: The drawer's tabs (user, 2026-12-16): combat per turret, economy (income, power, storage), utility (the network and sight).

## Methods

- `static count() -> int`
- `static currency(track: int) -> int`: The resource (a ResourceCatalog id) *track* is bought with: rubble for the economy tracks (storage included), essence for Core repair, ore for combat tracks and unlocks.
- `static debris_efficiency(level: int) -> float`: Share of a kill's rubble that drops at debris efficiency *level*.
- `static generator_rise(level: int) -> float`: How much more each generator costs per generator owned at generator design *level*.
- `static core_repair_per_minute(level: int) -> float`: HP the core repairs a minute at Core repair *level* (0 = none).
- `static is_storage(track: int) -> bool`
- `static storage_track(resource: int) -> int`: The storage track that raises *resource*'s cap (-1 if it has none).
- `static cost(track: int, level: int) -> int`: What the next level costs (in `currency()`) when the track is at *level*.
- `static is_maxed(track: int, level: int) -> bool`
- `static bonus(track: int, level: int) -> float`: What *level* levels add in total (0.45 = +45%).
- `static scale(track: int, level: int) -> float`: The multiplier a share track gives at *level* (1.0 at level 0).
- `static tab_of(track: int) -> Tab`: The drawer tab *track* is listed on.
- `static combat_track(kind: int, stat: Stat) -> int`: The combat track for *stat* of turret *kind* (a BuildingCatalog turret kind).
- `static is_unlock(track: int) -> bool`
- `static unlock_track(kind: int) -> int`: The track that unlocks turret *kind*, or -1 if it is available from the start.
- `static kind_of(track: int) -> int`: The turret kind a combat or unlock track belongs to, or -1 for economy tracks.
- `static required_unlock(track: int) -> int`: The unlock a track needs bought first (a locked turret's combat tracks), or -1.
- `static effect_text(track: int, level: int) -> String`: The total effect at *level* as text, e.g. "+45%".

## Uses

[BuildingCatalog](BuildingCatalog.md), [ResourceCatalog](ResourceCatalog.md)

## Used by

[BotPlayer](BotPlayer.md), [Buildings](Buildings.md), [Main](Main.md), [RunState](RunState.md), [UiContent](UiContent.md), [UpgradeDrawer](UpgradeDrawer.md), [UpgradeRow](UpgradeRow.md)

## Tested by

[test_bot](test_bot.md), [test_inspector](test_inspector.md), [test_management](test_management.md), [test_nests](test_nests.md), [test_run_state](test_run_state.md), [test_supply](test_supply.md), [test_tech_tree](test_tech_tree.md), [test_upgrades](test_upgrades.md)
