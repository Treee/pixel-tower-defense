# Buildings

`game/buildings.gd` · extends `Node2D`

All of the player's buildings and the power grid between them (DESIGN.md "Power grid", 2026-12-23). Placing a building costs rubble (buy; a generator's price rises with each one owned); the blueprint is then built with build power. Everything works anywhere (user, 2026-12-28: build anywhere in sight, transmitters are remote build power):
- the core and built generators with power make build power (free) into one pool at the core (RunState, ResourceCatalog.POWER, capped); `overdrive` doubles that and every build and refill rate, and then each point costs rubble;
- every building that isn't dark (EMP) draws from the pool directly, wherever it stands. When the pool can't cover everything it serves ammo first, then repair, then construction;
- turret magazines are a build power buffer: a turret refills from the pool at `refill_rate`, and its shots draw on what it holds;
- every site builds and repairs itself at `site_build_rate`; the core and each transmitter in reach add their build rate (`core_build_rate`, `transmitter_build_rate`, raised by transmitter levels), split evenly over the work in their reach: repairs, then transmitter blueprints, then the rest;
- built transmitters pick up the rubble and ore lying within their link range (what kills throw and turrets dig loose, on the GPU) into their stores; what they hold goes to the core's stock at once (dark, they fill up and wait);
- built extractors turn the gas of the vent they stand on into rubble, straight into the core's stock (`explosive_rubble_rate`, `poison_rubble_rate`);
- ground enemies bite buildings in their way (on the GPU); a damaged building is repaired, and a wrecked one becomes a ruin: a blueprint again that rebuilds by itself once its placement rubble is paid again (turret XP is kept). Draws links (colored by the build power flowing out along them, with dots moving at that rate), blueprints and bars; built buildings themselves are drawn by the GPU world (see `building_built`).

## Signals

- `building_built(slot: int, at: Vector2, kind: int, ammo: float, ore: float, xp: float, wear: float)`: A building finished (or a built one moved): the GPU world should show and run it with *ammo* shots loaded (a transmitter: rubble, plus *ore*), with its XP and *wear* (damage taken).
- `building_removed(slot: int)`: A building was sold or a built one is gone: the GPU world should drop it.
- `ammo_delivered(slot: int, shots: float, ore: float)`: The turret in *slot* refilled *shots* from the pool. Also sent with negative amounts when a transmitter's stores go to the core (rubble, and *ore*).
- `ammo_sent(kind: int, power: int)`: *power* build power left the pool as ammo for a turret of *kind* (tuning readout).
- `repaired(slot: int, hp: float)`: *hp* of wear was repaired on *slot*: the GPU world should take it off.
- `repair_sent(power: int)`: *power* build power left the pool to repair buildings (tuning readout).
- `building_ruined(slot: int)`: Enemies wrecked the building in *slot*: it is a ruin (a blueprint) now.
- `element_delivered(slot: int, shots: float)`: A refinery's aura gave the turret in *slot* *shots* element charges (the GPU world adds them).
- `element_changed(slot: int, element: int)`: The turret in *slot* came into a refinery's aura: its shots carry *element* (an ElementCatalog id) while its charges last.

## Properties

- `@export core_power_rate: float = 10.0`: Build power per second the core makes (3 until 2026-12-15, user: 10).
- `@export generator_power_rate: float = 2.0`: Build power per second each built generator with power makes.
- `@export overdrive_boost: float = 2.0`: Overdrive: build power output, build rates and refill rates are multiplied by this...
- `@export overdrive_rubble_per_power: int = 1`: ...and each point of build power costs this much rubble while it is on (build power is otherwise free; 2026-12-13).
- `@export explosive_rubble_rate: float = 2.0`: Rubble per second an extractor makes on a vent of explosive gas (more than poison: losing it is riskier; first numbers, 2026-12-28).
- `@export poison_rubble_rate: float = 1.0`: Rubble per second an extractor makes on a vent of poison gas.
- `@export site_build_rate: float = 5.0`: Build power per second every blueprint and damaged building puts into itself, wherever it stands, so nothing needs a transmitter to get built (user, 2026-12-28).
- `@export core_build_rate: float = 10.0`: Build power per second the core adds to the repairs and blueprints in its reach.
- `@export transmitter_build_rate: float = 10.0`: Build power per second each transmitter adds to the repairs and blueprints in its reach (as much as the core; user, 2026-12-28: building far out was too slow at 2).
- `@export transmitter_level_bonus: float = 0.2`: Build rate a transmitter gains per level, as a share of its base (RelayLevels).
- `@export refill_rate: float = 2.0`: Build power per second one turret's magazine (a refinery's tank) can take from the pool.
- `@export_range(0.02, 0.5, 0.01) supply_interval: float = 0.1`: Seconds between supply steps (refill, repair, construction, shipping stores): the grid doesn't need every frame, and each step hands out what the time since the last one allows.
- `@export_range(0.1, 4.0, 0.1) problem_sweep_ms: float = 1.0`: Milliseconds per frame the problem sweep may take (see problems()): it checks buildings a slice at a time, so with 100k buildings a full pass takes a few seconds instead of one frame of a second or more (scale bench, 2026-12-23).
- `@export element_reserve_power: float = 2.0`: Element charges a turret in a refinery's aura keeps on hand, in build power's worth of its shots; it is topped up once it falls below half of that.
- `@export repair_per_power: float = 5.0`: HP of wear one build power repairs.
- `@export link_range: float = 28.0`: Network link range in world pixels (relays to relays, relays to buildings, and how far a relay builds and repairs). 28 since 2026-12-23 (user: a little more range; was 24).
- `@export spacing: float = 6.0`: Minimum distance between building centers, in world pixels.
- `@export link_load_colors: Gradient`: Link color by flow (build power per second over `flow_full`, 0 to 1): white idle, green, yellow, red, deep red at full. Built in code when left empty.
- `@export flow_full: float = 10.0`: Build power per second through a link that draws it in the gradient's last color.
- `@export flow_smoothing: float = 1.0`: Seconds over which a link's shown flow follows the real one (so dots don't jump).
- `@export flow_dot_speed: float = 30.0`: How fast the flow dots move along links, in world pixels per second.
- `@export flow_dots_per_power: float = 1.0`: Dots per build power flowing (1: one dot passes for every point of build power).
- `@export_range(0.0, 1.0, 0.05) link_glow: float = 0.35`: Glow around busy links: halo opacity at full flow (idle links don't glow).
- `@export_range(0.5, 6.0, 0.25) link_glow_width: float = 3.0`: Widest halo, in world pixels, at full flow.
- `@export_range(0.0, 1.0, 0.05) hp_bar_below: float = 0.95`: The HP bar shows only below this share of full HP (a building above it draws none).
- `@export_range(0.0, 1.0, 0.05) ammo_bar_below: float = 0.5`: The ammo bar shows only below this share of a full magazine, so firing turrets stay quiet.
- `@export_range(1.0, 8.0, 0.5) detail_min_zoom: float = 3.0`: Zoom (screen pixels per world pixel) from which bars, level dots and flow dots are drawn: below it they are under a pixel and skipped, so a zoomed-out view of a huge base doesn't walk every building each frame (scale bench, 2026-12-23).
- `@export_range(0.1, 4.0, 0.1) level_sweep_ms: float = 1.0`: Milliseconds per frame spent taking in the GPU's levels (see set_ammo_levels): ammo, stores, XP and wear are copied a slice of the buildings at a time, so with 100k buildings a full pass takes about a second instead of a tenth of a second in one frame (scale bench, 2026-12-28). A small base is taken in whole at once.
- `layout: BuildingLayout = BuildingLayout.new()`
- `network: Network = Network.new()`
- `overdrive: bool = false`: The core's overdrive switch (see `overdrive_boost`).
- `income_scale: float = 1.0`: What the tech tree multiplies build power and extractor income by (Economy track).
- `tech_damage_level: int = 0`: The tech tree's Damage level: part of combat_scales.

## Constants

- `HP_FULL_COLOR: Color = Color(0.4, 1.0, 0.45)`: HP bar colors: healthy, then wrecked.
- `AMMO_ALERT_SECONDS: float = 3.0`: A turret counts as out of ammo once it has been empty this long.

Also: `POWER_COLOR: Color = Color(1.0, 0.85, 0.4)`, `AMMO_COLOR: Color = Color(1.0, 0.45, 0.35)`, `RUBBLE_COLOR: Color = Color(0.8, 0.6, 0.4)`, `ORE_COLOR: Color = Color(0.95, 0.55, 0.3)`, `LEVEL_COLOR: Color = Color(1.0, 1.0, 0.85)`, `RUIN_COLOR: Color = Color(1.0, 0.3, 0.2)`, `HP_LOW_COLOR: Color = Color(1.0, 0.25, 0.15)`, `BLUEPRINT_ALPHA: float = 0.45`, `PROBLEM_NAMES: Array[String]`, `HALO_BINS: int = 4`, `DOT_CELL: float = 64.0`

## Enums

- `Work { REPAIR, RELAY_BUILD, BUILD }`: The work relays put build rate into, in the order they serve it: repairs, then transmitter blueprints (the grid grows before what will hang off it; user, 2026-12-16), then the rest.
- `Problem { RUIN, DARK, NO_AMMO, STORE_FULL }`: Trouble worth a marker over the building and an alert (see `problems()`), most urgent first. Normal construction and routine damage are not trouble.

## Methods

- `set_world_size(world_size: int) -> void`: Keeps the layout's spacing mask for a *world_size* map (see BuildingLayout.enable_mask).
- `set_masks(masks: WorldMasks) -> void`: Hands down the world masks (main keeps them current): they say which vent an extractor stands on.
- `setup(run_state: RunState, core_at: Vector2, core_radius: float, max_buildings: int = 0) -> void`: Hands down what the buildings need: the run's wallet and where the core is.
- `apply_upgrade(track: int, level: int) -> void`: Applies an upgrade track (an UpgradeCatalog id) at *level*; tracks that aren't about buildings or the grid are ignored.
- `magazine_of(kind: int) -> float`: Shots a turret of *kind* holds, with the Magazine size upgrade; a refinery's fuel tank (0 for other buildings).
- `store_size() -> float`: Rubble or ore one transmitter holds at most (each).
- `shots_per_power(kind: int) -> float`: Shots one build power of ammo gives a turret of *kind* (with the Ammo efficiency upgrade); a refinery stores build power as it comes (one fuel each).
- `placement_cost(kind: int, extra: int = 0) -> int`: Rubble it costs to place a *kind* now; *extra* more generators counted as owned (to price several placed at once). Each generator costs more per generator owned (blueprints included); the Generator design upgrade lowers the rise.
- `buy(at: Vector2, kind: int) -> int`: Pays the placement cost in rubble and places the blueprint; returns its slot, or BuildingLayout.NO_BUILDING when the rubble isn't there.
- `place(at: Vector2, kind: int) -> int`: Places a blueprint of *kind* without charging for it (buy charges); it is built once its cost in build power has been put in.
- `refund_of(slot: int) -> int`: Rubble selling *slot* gives back: what its placement cost (nothing for a ruin whose rebuild isn't paid yet).
- `move(slots: Array[int], offset: Vector2) -> void`: Moves the buildings in *slots* by *offset* (built ones keep running and keep their ammo or stored rubble).
- `sell(slot: int) -> int`: Removes *slot* and returns its refund in rubble (see refund_of); the build power put into it is lost.
- `toggle_overdrive() -> void`
- `power_rate() -> float`: Build power per second the core and generators with power make now (overdrive included).
- `rubble_cost_per_power() -> int`: Rubble burned per point of build power now: none, unless overdrive is on.
- `build_rate_of(relay: int) -> float`: Build power per second *relay* (Network.CORE or a transmitter) can put into the work in its reach now: the core's or a transmitter's rate, its level and overdrive included. Not asking whether it is dark (see has_power).
- `site_rate() -> float`: Build power per second a site puts into itself, with no relay in reach (overdrive included).
- `build_rate_at(at: Vector2) -> float`: The most build power per second a lone job at *at* would get now: its own site_rate and every working relay in reach.
- `build_rate() -> float`: The most build power per second the base can put to work now: build_rate_of every working relay, and the site_rate of each job there is.
- `turret_refill_rate() -> float`: Build power per second one turret can refill now (overdrive included).
- `build_busy() -> float`: Share of the whole grid's build rate the last supply step put to work (repair and construction), 0 to 1.
- `shut_down() -> void`: The core has fallen: no more build power, ammo, repairs or shipping.
- `backlog() -> int`: Build power still missing across every blueprint (ruins included).
- `ammo_waiting(seconds: float) -> int`: Turrets that have been empty for at least *seconds*: dark, or the pool ran dry.
- `build_waiting() -> int`: Blueprints (and paid ruins) waiting for build power.
- `longest_waiting(seconds: float) -> int`: The paid blueprint (or ruin) that has waited longest for build power, if it has waited at least *seconds*; BuildingLayout.NO_BUILDING when none has. The bot puts a transmitter by it when the pool has power but the build rate there falls short.
- `generator_count() -> int`: Built generators that aren't dark.
- `vent_gas_of(slot: int) -> int`: The gas (VentSpot.Gas) under the extractor in *slot*, or VentSpot.NONE.
- `gas_rubble_rate(gas: int) -> float`: Rubble per second an extractor makes from *gas* (VentSpot.Gas; nothing from NONE).
- `extract_rate_of(slot: int) -> float`: Rubble per second the extractor in *slot* makes now (nothing while it is dark or not built).
- `extract_rate() -> float`: Rubble per second all extractors make now.
- `has_power(slot: int) -> bool`: Whether *slot* gets build power now: anything that isn't dark does, wherever it stands (user, 2026-12-28).
- `network_stats(limit: int = 8) -> Dictionary`: The grid's measured state for the statistics window: built buildings per kind, blueprints, build power made per second, the grid's build rate and how much of it worked, the build power per second going into ammo, what is waiting ([repairs, empty turrets, blueprints]), the build power still missing and the *limit* links with the most flowing out along them ({from, to (names), rate (build power per second)}), busiest first.
- `problems() -> Array[Dictionary]`: Every building in trouble, at most one problem each (the most urgent): [{slot, kind, at, problem}] with problem a `Problem`, lowest slot first. For the exception markers and alerts. The problems come from a sweep that checks buildings a slice at a time (problem_sweep_ms a frame, and once more here), so with many buildings a change shows up within a pass, not at once; a small base is checked whole on every call.
- `problem_of(slot: int) -> int`: *slot*'s most urgent `Problem`, or -1.
- `info(slot: int) -> BuildingInfo`: A snapshot of *slot* (or Network.CORE) for the UI, or null when there is no such building (sold). See BuildingInfo.
- `infos(slots: Array[int]) -> Array[BuildingInfo]`: Snapshots of several buildings at once; sold slots are left out.
- `turret_dps(slot: int) -> float`: Rough damage per second of the turret in *slot*: its kind's base DPS with the combat upgrades and its turret level (0 for anything else).
- `total_dps() -> float`: The whole base's rough turret damage per second: turret_dps of every built turret (for the wave log, against WaveDirector.expected_dps).
- `combat_scales(kind: int) -> Vector3`: A turret kind's combat multipliers: (damage, fire rate, range), from this run's upgrades and the tech tree. Main hands them on to the GPU.
- `set_ammo_levels(levels: PackedVector4Array) -> void`: Takes the turrets' ammo, the transmitters' stores and every building's wear as read from the GPU (see `GpuWorld.ammo_read`); buildings worn down to nothing become ruins. They are copied in a slice at a time (level_sweep_ms now and each frame): a small base at once.
- `set_element_shots(shots: PackedFloat32Array) -> void`: Takes each slot's element charges as read from the GPU (see `GpuWorld.element_shots_read`), then lets the refineries' auras top turrets up.
- `element_of(slot: int) -> int`: The element the refinery in *slot* makes (ElementCatalog id).
- `set_refinery_element(slot: int, element: int) -> bool`: Sets the element the refinery in *slot* makes (one of ElementCatalog.AMMO); returns whether it changed. Turrets in its aura switch at the next feed (their charges carry over).
- `element_shots_of(slot: int) -> float`: The element charges the turret in *slot* holds (as last read, plus charges sent since).
- `set_dark(seconds: PackedFloat32Array) -> void`: Takes the GPU's dark seconds per slot (an electric enemy's EMP), read with the ammo.
- `is_dark(slot: int) -> bool`: True while *slot* is knocked out by an EMP.
- `hp_of(slot: int) -> float`: HP a built building has left (0 for blueprints).
- `is_ruin(slot: int) -> bool`
- `ruin(slot: int) -> void`: Enemies wrecked *slot*: it becomes a ruin, a blueprint again with no progress, which rebuilds like any blueprint once its placement rubble is paid again (now if the rubble is there, otherwise as soon as it is). Ammo, stores and wear are lost; XP is kept.
- `debug_complete(slot: int) -> void`: Test helper (scenario tests, MCP): finishes *slot*'s construction at once, as if the last build power went in. A turret is built empty and refills as usual.
- `level_of(slot: int) -> int`: A turret's level (TurretLevels) or a transmitter's (RelayLevels); 0 for anything else.

## Private methods

`_point_name`, `_sweep_problems`, `_turret_info`, `_core_info`, `_relay_info`, `_num`, `_sweep_levels`, `_take_level`, `_note_ammo`, `_note_wear`, `_adjust_level`, `_set_element_shots`, `_feed_auras`, `_process`, `_pay_ruins`, `_produce`, `_extract`, `_supply`, `_refill`, `_work`, `_put_work`, `_need_of`, `_put_repair`, `_put_build`, `_owed_total`, `_charge_pool`, `_ship_stores`, `_relay_changed`, `_forget_reach_near`, `_refresh_grid`, `_relay_powered`, `_reach_of`, `_update_flow`, `_cache_links`, `_add_leg`, `_link_key`, `_boost`, `_rebuild_network`, `_add_progress`, `_emit_built`, `_draw`, `_draw_links`, `_draw_flow_dots`, `_draw_blueprints`, `_draw_blueprint`, `_draw_marks`, `_default_load_colors`, `_draw_bar`

## In scenes and resources

- `game/main.tscn` node `Buildings` (Node2D)

## Uses

[BuildingCatalog](BuildingCatalog.md), [BuildingInfo](BuildingInfo.md), [BuildingLayout](BuildingLayout.md), [ElementCatalog](ElementCatalog.md), [FrameCosts](FrameCosts.md), [Network](Network.md), [RelayLevels](RelayLevels.md), [ResourceCatalog](ResourceCatalog.md), [RunState](RunState.md), [TechCatalog](TechCatalog.md), [TurretLevels](TurretLevels.md), [UpgradeCatalog](UpgradeCatalog.md), [VentSpot](VentSpot.md), [WorldMasks](WorldMasks.md)

## Used by

[AlertBoard](AlertBoard.md), [BotPlayer](BotPlayer.md), [BuildController](BuildController.md), [CursorTooltip](CursorTooltip.md), [FirepowerLayer](FirepowerLayer.md), [Hud](Hud.md), [Inspector](Inspector.md), [Main](Main.md), [PlayerActions](PlayerActions.md), [PowerLayer](PowerLayer.md), [ScaleBase](ScaleBase.md), [StatisticsWindow](StatisticsWindow.md), [unit_scale](unit_scale.md)

## Tested by

[ScenarioTest](ScenarioTest.md), [test_alerts](test_alerts.md), [test_bot](test_bot.md), [test_building_damage](test_building_damage.md), [test_extractor](test_extractor.md), [test_inspector](test_inspector.md), [test_phase5](test_phase5.md), [test_refinery](test_refinery.md), [test_supply](test_supply.md), [test_tech_tree](test_tech_tree.md), [test_turret_levels](test_turret_levels.md), [test_upgrades](test_upgrades.md)
