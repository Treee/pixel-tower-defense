# BuildingCatalog

`game/data/building_catalog.gd` · extends `RefCounted`

Building kinds for the playable slice. Turrets are the combat buildings (kinds 0–4, ids match T_GUN.. in shaders/turret_common.glslinc, where their behavior and cooldowns live); utility buildings (transmitter, generator, refinery, extractor) come after them. (Not the first extractor, kind 7, which gathered piles and cut rock and went on 2026-12-21.) The five turret ids keep their stand-in names in code; players see the roster's working names (user, 2026-12-21; DESIGN.md "First set accepted"): GUN = Riveter, RAIL = Drill, MORTAR = Charge, PULSE = Emitter, FLAME = Sprayer. Every building is placed as a blueprint and built by build-power packets from the network.

## Constants

- `FLAME: int = 4`: Sprayer (user, 2026-12-21; was the Flame): a short cone of water that hurts every ground enemy in it a little and wets the ground for a few seconds. Fire returns as its ammo (step 3).
- `REFINERY: int = 7`: Refinery (user, 2026-12-21; roster step 3): takes build power from the network as fuel and gives turrets within REFINERY_AURA charges of the element the player set on it (ElementCatalog.AMMO); a turret whose charges run out fires plain shots (DESIGN.md "Step 3"). The base of all elemental ammo. Kind 7 was the extractor's until 2026-12-21.
- `REFINERY_AURA: float = 12.0`: How far a refinery's aura reaches, in world pixels (from its center to a turret's).
- `REFINERY_ELEMENT: int = ElementCatalog.FIRE`: The element a new refinery's aura gives (ElementCatalog id) until the player picks another.
- `EXTRACTOR: int = 8`: Extractor (user, 2026-12-28; #45, DESIGN.md "Extractor on gas vents"): stands on a gas vent and nowhere else, stops its leak and turns the gas into rubble straight for the core (Buildings.extract_rate_of).
- `TURRET_KINDS: int = 5`: Kinds below this are turrets.
- `COSTS: Array[int] = [10, 25, 30, 15, 30, 6, 12, 20, 20]`: Build power needed to finish the building (one packet carries one).
- `RUBBLE_COSTS: Array[int] = [10, 25, 30, 15, 30, 6, 100, 40, 60]`: Rubble paid when the blueprint is placed (a generator's price also rises with each generator owned: Buildings.placement_cost).
- `HP: Array[float]`: Damage a building takes from enemy bites before it is wrecked and becomes a ruin (2026-12-14, first numbers): transmitters and generators are fragile.
- `RANGES: Array[float] = [23.0, 18.0, 38.0, 12.0, 14.0, 0.0, 0.0, 0.0, 0.0]`: Turret range in world pixels (sized for the 128 px slice world); 0 for utility buildings. The Drill: 16 (user, 2026-12-21; the railgun reached 28). Every turret +2-4 px (user, 2026-12-23: "increase range a little bit"; were 20, 16, 34, 10, 12).
- `SIGHTS: Array[float]`: Sight radius in world pixels, for fog of war. The mortar sees less than it can reach, so it needs other buildings (or the core) to spot for it. Every sight +7 px (user, 2026-12-15): buildings see a bit past what they reach. 2026-12-23: turret sights up with their ranges, the transmitter's with the link range (were 29, 25, 21, 19, 21, 27).
- `BASE_DPS: Array[float] = [4.0, 5.0, 4.0, 1.2, 1.0]`: Shots a full magazine holds, and shots one build power of ammo brings (before the Ammo efficiency upgrade; 2026-12-13: 2x dearer than before the economy rework, after a first try at 2.5x starved the links). A transmitter (2026-12-18: it picks up piles) uses the same fields for its rubble store and the rubble one shipment carries. Rough damage per second of each turret kind at base (gun 1 every 0.25 s, railgun 3 every 1.5 s through several, mortar blasts, pulse 0.6 every 0.5 s to all near): only to size enemy buildings to the player's power (DenDirector), not used in combat. Flame: 0.75 every 0.25 s to every ground enemy in its cone, plus the fire it leaves. 2026-12-21: the Drill 0.2 every 0.1 s ramping to 4x over 3 s (about 5 on average), the Sprayer 0.25 every 0.25 s.
- `MAGAZINES: Array[float]`: The mortar held 4 until 2026-12-15 (user: it shot once or twice, then waited for ammo). The Drill (2026-12-21) fires 10 pulses a second: 60 held, 12 a packet (about the railgun's packets per second of firing). A refinery's are its fuel tank, in build power (one packet brings one).
- `WHITELISTS: Array[int] = [0xF, 0xE, 0xF, 0xF, 0x7, 0, 0, 0, 0]`: Bit per agent kind the turret may target (swarm, multipixel, digger, flyer). The Drill holds its beam for bigger prey (swarm pixels on the line are still hit); the Sprayer can't reach flyers.
- `GLYPHS: Array[int]`: Each kind's 5x5 icon as a bitmask: bit y * 5 + x is lit. The GPU draws building bodies with it (mirrored in `turrets.glsl` GLYPHS: keep both in sync) and the UI makes its icons from it (UiIcons).

Also: `GUN: int = 0`, `RAIL: int = 1`, `MORTAR: int = 2`, `PULSE: int = 3`, `TRANSMITTER: int = 5`, `GENERATOR: int = 6`, `NAMES: Array[String]`, `AMMO_PER_PACKET: Array[float] = [5.0, 12.0, 0.5, 1.5, 2.5, 5.0, 0.0, 1.0, 0.0]`, `COLORS: Array[Color]`, `DESCRIPTIONS: Array[String]`

## Methods

- `static is_turret(kind: int) -> bool`
- `static uses_ammo(kind: int) -> bool`: Kinds the network sends ammo packets to: turrets (shots) and refineries (fuel).
- `static has_store(kind: int) -> bool`: Kinds that pick up piles into a store the network ships to the core: transmitters (2026-12-18).

## Uses

[ElementCatalog](ElementCatalog.md)

## Used by

[AlertBoard](AlertBoard.md), [BotPlayer](BotPlayer.md), [BuildCatalog](BuildCatalog.md), [BuildController](BuildController.md), [Buildings](Buildings.md), [FirepowerLayer](FirepowerLayer.md), [GpuWorld](GpuWorld.md), [Inspector](Inspector.md), [InspectorText](InspectorText.md), [Main](Main.md), [MilestoneCatalog](MilestoneCatalog.md), [Network](Network.md), [PlayerActions](PlayerActions.md), [PowerLayer](PowerLayer.md), [Quickbar](Quickbar.md), [RunState](RunState.md), [ScaleBase](ScaleBase.md), [StatisticsText](StatisticsText.md), [TechCatalog](TechCatalog.md), [UiContent](UiContent.md), [UiIcons](UiIcons.md), [unit_scale](unit_scale.md), [UpgradeCatalog](UpgradeCatalog.md), [UpgradeRow](UpgradeRow.md), [WaveLog](WaveLog.md)

## Tested by

[bench_bot_scenarios](bench_bot_scenarios.md), [bench_overlay_scenarios](bench_overlay_scenarios.md), [bench_pace_scenarios](bench_pace_scenarios.md), [bench_scale_scenarios](bench_scale_scenarios.md), [test_alerts](test_alerts.md), [test_beam_scenarios](test_beam_scenarios.md), [test_boss_scenarios](test_boss_scenarios.md), [test_bot](test_bot.md), [test_building_damage](test_building_damage.md), [test_building_layout](test_building_layout.md), [test_building_scenarios](test_building_scenarios.md), [test_canopy_scenarios](test_canopy_scenarios.md), [test_chip_scenarios](test_chip_scenarios.md), [test_combat_scenarios](test_combat_scenarios.md), [test_dens](test_dens.md), [test_dig_scenarios](test_dig_scenarios.md), [test_extractor](test_extractor.md), [test_extractor_scenarios](test_extractor_scenarios.md), [test_floating_hud](test_floating_hud.md), [test_grove_scenarios](test_grove_scenarios.md), [test_hardness_scenarios](test_hardness_scenarios.md), [test_horde_digger_scenarios](test_horde_digger_scenarios.md), [test_horde_element_scenarios](test_horde_element_scenarios.md), [test_horde_flyer_scenarios](test_horde_flyer_scenarios.md), [test_horde_scenarios](test_horde_scenarios.md), [test_inspector](test_inspector.md), [test_lifetime_scenarios](test_lifetime_scenarios.md), [test_management](test_management.md), [test_material_scenarios](test_material_scenarios.md), [test_milestones](test_milestones.md), [test_network](test_network.md), [test_noise](test_noise.md), [test_overlay_scenarios](test_overlay_scenarios.md), [test_overlays](test_overlays.md), [test_perf_scenarios](test_perf_scenarios.md), [test_phase5](test_phase5.md), [test_pickup_scenarios](test_pickup_scenarios.md), [test_pocket_scenarios](test_pocket_scenarios.md), [test_power_scenarios](test_power_scenarios.md), [test_refinery](test_refinery.md), [test_refinery_scenarios](test_refinery_scenarios.md), [test_status_scenarios](test_status_scenarios.md), [test_supply](test_supply.md), [test_surface_scenarios](test_surface_scenarios.md), [test_target_scenarios](test_target_scenarios.md), [test_tech_tree](test_tech_tree.md), [test_terrain_scenarios](test_terrain_scenarios.md), [test_turret_levels](test_turret_levels.md), [test_turret_upload](test_turret_upload.md), [test_ui_foundation](test_ui_foundation.md), [test_undiscovered_scenarios](test_undiscovered_scenarios.md), [test_upgrades](test_upgrades.md), [test_waves](test_waves.md)
