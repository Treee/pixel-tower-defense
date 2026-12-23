# Buildings

`game/buildings.gd` · extends `Node2D`

All of the player's buildings and the supply network between them. Placing a building costs rubble (buy; a generator's price rises with each one owned); the blueprint is then built by build power; turrets fire ammo, which is build power too, turned into shots the moment it reaches them. Everything travels as packets along links:
- the core and built, connected generators make build power (free), stored in the core's pool (RunState, ResourceCatalog.POWER, capped); `overdrive` doubles that and every packet rate, and then each point costs rubble;
- the core and each generator send packets out of the pool at their own rates; who gets the next one is up to the relays' supply modes and connection order (`scheduler`);
- built transmitters pick up the rubble and ore lying within their link range (what kills throw and turrets dig loose, on the GPU) into their stores and ship them to the core as packets;
- ground enemies bite buildings in their way (on the GPU); a damaged building asks for build power to repair it, and a wrecked one becomes a ruin: a blueprint again that rebuilds by itself once its placement rubble is paid again (turret XP is kept). Draws links, blueprints and packets; built buildings themselves are drawn by the GPU world (see `building_built`).

## Signals

- `building_built(slot: int, at: Vector2, kind: int, ammo: float, ore: float, xp: float, wear: float)`: A building finished (or a built one moved): the GPU world should show and run it with *ammo* shots loaded (a transmitter: rubble, plus *ore*), with its XP and *wear* (damage taken).
- `building_removed(slot: int)`: A building was sold or a built one is gone: the GPU world should drop it.
- `ammo_delivered(slot: int, shots: float, ore: float)`: An ammo packet reached the turret in *slot*. Also sent with negative amounts when an transmitter ships rubble or *ore* out of its stores.
- `ammo_sent(kind: int, power: int)`: *power* build power left the pool as ammo for a turret of *kind* (tuning readout).
- `repaired(slot: int, hp: float)`: A repair packet reached *slot*: the GPU world should take *hp* off its wear.
- `repair_sent(power: int)`: *power* build power left the pool to repair a building (tuning readout).
- `building_ruined(slot: int)`: Enemies wrecked the building in *slot*: it is a ruin (a blueprint) now.
- `element_delivered(slot: int, shots: float)`: A refinery's aura gave the turret in *slot* *shots* element charges (the GPU world adds them).
- `element_changed(slot: int, element: int)`: The turret in *slot* came into a refinery's aura: its shots carry *element* (an ElementCatalog id) while its charges last.

## Properties

- `@export core_power_rate: float = 10.0`: Build power per second the core makes (3 until 2026-12-15, user: 10).
- `@export core_packet_rate: float = 10.0`: Packets per second the core sends out of the pool (construction or ammo); kept equal to core_power_rate so it can send what it makes (was 4).
- `@export generator_power_rate: float = 2.0`: Build power per second each built, connected generator makes.
- `@export generator_packet_rate: float = 2.0`: Packets per second each built, connected generator sends (its own branch first).
- `@export overdrive_boost: float = 2.0`: Overdrive: build power output, packet rates and link capacity are multiplied by this...
- `@export overdrive_rubble_per_power: int = 1`: ...and each point of build power costs this much rubble while it is on (build power is otherwise free; 2026-12-13).
- `@export store_ship_rate: float = 2.0`: Shipments per second each connected transmitter sends from its store to the core (each carries up to BuildingCatalog.AMMO_PER_PACKET of rubble or ore).
- `@export store_ship_wait: float = 2.0`: Seconds a transmitter holds a part load before shipping it anyway (full loads go at once).
- `@export element_reserve_power: float = 2.0`: Element charges a turret in a refinery's aura keeps on hand, in build power's worth of its shots; it is topped up once it falls below half of that.
- `@export packet_speed: float = 30.0`: How fast packets travel along links, in world pixels per second.
- `@export link_range: float = 28.0`: Network link range in world pixels (relays to relays, relays to buildings). 28 since 2026-12-23 (user: a little more range; was 24).
- `@export mesh_neighbors: int = 4`: How many of its nearest transmitters in reach each relay links to (the mesh packets choose routes on; 0: a tree, one way to the core). See Network.
- `@export link_capacity: float = 6.0`: Packets per second one link lets in, per direction (see LinkGate); a packet waits at the relay while its next link is full. 6 since 2026-12-23 (was 4: one trunk out of the core ran full from W10 while the pool sat full).
- `@export link_load_colors: Gradient`: Link color by load (packets per second over capacity, 0 to 1): white idle, green healthy, yellow half full, red at 90%, deep red when full. Built in code when left empty.
- `@export_range(0.0, 1.0, 0.05) link_glow: float = 0.35`: Glow around busy links: halo opacity at full load (idle links don't glow).
- `@export_range(0.5, 6.0, 0.25) link_glow_width: float = 3.0`: Widest halo, in world pixels, at full load.
- `@export spacing: float = 6.0`: Minimum distance between building centers, in world pixels.
- `@export repair_per_power: float = 5.0`: HP of wear one build power repairs.
- `@export_range(0.0, 1.0, 0.05) hp_bar_below: float = 0.95`: The HP bar shows only below this share of full HP (a building above it draws none).
- `@export_range(0.0, 1.0, 0.05) ammo_bar_below: float = 0.5`: The ammo bar shows only below this share of a full magazine, so firing turrets stay quiet.
- `layout: BuildingLayout = BuildingLayout.new()`
- `network: Network = Network.new()`
- `scheduler: SupplyScheduler = SupplyScheduler.new()`: Who gets the next packet: each relay's supply mode and connection order.
- `overdrive: bool = false`: The core's overdrive switch (see `overdrive_boost`).

## Constants

- `HP_FULL_COLOR: Color = Color(0.4, 1.0, 0.45)`: HP bar colors: healthy, then wrecked.
- `BUILD_RELAYS: int = 3`: _shared_queues' fourth queue: the transmitter blueprints of BUILD (served first).
- `AMMO_ALERT_SECONDS: float = 3.0`: A turret counts as out of ammo once it has waited this long with none on its way.

Also: `POWER_COLOR: Color = Color(1.0, 0.85, 0.4)`, `AMMO_COLOR: Color = Color(1.0, 0.45, 0.35)`, `RUBBLE_COLOR: Color = Color(0.8, 0.6, 0.4)`, `ORE_COLOR: Color = Color(0.95, 0.55, 0.3)`, `LEVEL_COLOR: Color = Color(1.0, 1.0, 0.85)`, `REPAIR_COLOR: Color = Color(0.45, 1.0, 0.55)`, `RUIN_COLOR: Color = Color(1.0, 0.3, 0.2)`, `DARK_LINK_COLOR: Color = Color(0.5, 0.5, 0.6, 0.2)`, `HP_LOW_COLOR: Color = Color(1.0, 0.25, 0.15)`, `BLUEPRINT_ALPHA: float = 0.45`, `QUEUE_NAMES: Array[String] = ["Repair", "Ammo", "Construction"]`, `PROBLEM_NAMES: Array[String]`

## Enums

- `Cargo { POWER, AMMO, RUBBLE, ORE, REPAIR }`: What a packet carries: build power for a blueprint, build power for a turret (shots once it arrives), or goods for the core.
- `Queue { REPAIR, AMMO, BUILD }`: The three request queues (user, 2026-12-15): repairs, ammo and construction each keep their own line and order, and every core or generator serves them in turn (a queue with nothing waiting passes its turn on), so a long build order never holds up ammo or repairs.
- `Step { MOVED, WAITING, LOST }`: What a packet standing at a node did about its next leg.
- `Problem { RUIN, DISCONNECTED, DARK, NO_AMMO, STORE_FULL }`: Trouble worth a marker over the building and an alert (see `problems()`), most urgent first. Normal construction and routine damage are not trouble.

## Methods

- `set_world_size(world_size: int) -> void`: Hands down what the buildings need: the run's wallet and where the core is. Keeps the layout's spacing mask for a *world_size* map (see BuildingLayout.enable_mask).
- `setup(run_state: RunState, core_at: Vector2, core_radius: float) -> void`
- `apply_upgrade(track: int, level: int) -> void`: Applies an upgrade track (an UpgradeCatalog id) at *level*; tracks that aren't about buildings or packets are ignored.
- `magazine_of(kind: int) -> float`: Shots a turret of *kind* holds, with the Magazine size upgrade; a refinery's fuel tank (0 for other buildings).
- `store_size() -> float`: Rubble or ore one transmitter holds at most (each).
- `shots_per_power(kind: int) -> float`: Shots one build power of ammo gives a turret of *kind* (with the Ammo efficiency upgrade); a refinery stores build power as it comes (one fuel each).
- `placement_cost(kind: int, extra: int = 0) -> int`: Rubble it costs to place a *kind* now; *extra* more generators counted as owned (to price several placed at once). Each generator costs more per generator owned (blueprints included); the Generator design upgrade lowers the rise.
- `buy(at: Vector2, kind: int) -> int`: Pays the placement cost in rubble and places the blueprint; returns its slot, or BuildingLayout.NO_BUILDING when the rubble isn't there.
- `place(at: Vector2, kind: int) -> int`: Places a blueprint of *kind* without charging for it (buy charges); it is built once its cost in build power arrives.
- `refund_of(slot: int) -> int`: Rubble selling *slot* gives back: what its placement cost (nothing for a ruin whose rebuild isn't paid yet).
- `move(slots: Array[int], offset: Vector2) -> void`: Moves the buildings in *slots* by *offset* (built ones keep running and keep their ammo or stored rubble).
- `sell(slot: int) -> int`: Removes *slot* and returns its refund in rubble (see refund_of); the build power it received is lost.
- `toggle_supply_mode(relay: int) -> void`: Flips a relay (Network.CORE or a built transmitter) between First come and Round robin.
- `move_connection(relay: int, id: int, step: int) -> void`: Moves *id* *step* places in *relay*'s connection order (negative: served earlier).
- `toggle_overdrive() -> void`
- `link_rate() -> float`: Packets per second each link lets through now (upgrade and overdrive included).
- `power_rate() -> float`: Build power per second the core and connected generators make now (overdrive included).
- `rubble_cost_per_power() -> int`: Rubble burned per point of build power now: none, unless overdrive is on.
- `packet_rate() -> float`: Packets per second the core and connected generators can send now, together.
- `shut_down() -> void`: The core has fallen: no more build power, ammo, repairs or shipping; packets on their way are lost.
- `backlog() -> int`: Build power still missing across every blueprint (ruins included).
- `ammo_waiting(seconds: float) -> int`: Turrets that have wanted ammo for at least *seconds*: the packets aren't keeping up (stored build power can sit full meanwhile, since the packet rate is the limit).
- `busiest_link_load() -> float`: How busy the busiest network link has been lately, 0 (idle) to 1 (full); see LinkGate.load.
- `full_relay_links(threshold: float) -> Array[PackedVector2Array]`: The links between two relays (the core or connected transmitters) that have run at *threshold* load or more lately (either direction), busiest first, each as its two end points. Links to other buildings are left out: only trunks can be doubled by another relay.
- `full_link_name(link: PackedVector2Array) -> String`: A link's name for the log: its two ends ("Core - Transmitter #4").
- `build_waiting() -> int`: Blueprints (and paid ruins) waiting for build power.
- `generator_count() -> int`: Built generators linked to the network.
- `power_per_packet() -> float`: Build power one packet carries (on average, with the packet size upgrade).
- `network_stats(limit: int = 8) -> Dictionary`: The network's measured state for the statistics window: built buildings per kind, blueprints, build power and packets per second, the link rate, packets in flight, the three request queues' lengths, the build power still missing and the *limit* busiest links ({from, to (names), load 0-1, rate (packets per second the link takes)}), busiest first.
- `problems() -> Array[Dictionary]`: Every building in trouble, at most one problem each (the most urgent): [{slot, kind, at, problem}] with problem a `Problem`. For the exception markers and alerts; a scan of every building, so call it a few times a second at most.
- `problem_of(slot: int) -> int`: *slot*'s most urgent `Problem`, or -1.
- `info(slot: int) -> BuildingInfo`: A snapshot of *slot* (or Network.CORE) for the UI, or null when there is no such building (sold). See BuildingInfo.
- `infos(slots: Array[int]) -> Array[BuildingInfo]`: Snapshots of several buildings at once (the request queues are only gathered once); sold slots are left out.
- `turret_dps(slot: int) -> float`: Rough damage per second of the turret in *slot*: its kind's base DPS with the combat upgrades and its turret level (0 for anything else).
- `total_dps() -> float`: The whole base's rough turret damage per second: turret_dps of every built turret (for the wave log, against WaveDirector.expected_dps).
- `combat_scales(kind: int) -> Vector3`: A turret kind's combat upgrade multipliers: (damage, fire rate, range).
- `set_ammo_levels(levels: PackedVector4Array) -> void`: Takes the turrets' ammo, the transmitters' stores and every building's wear as read from the GPU (see `GpuWorld.ammo_read`); buildings worn down to nothing become ruins.
- `set_element_shots(shots: PackedFloat32Array) -> void`: Takes each slot's element charges as read from the GPU (see `GpuWorld.element_shots_read`), then lets the refineries' auras top turrets up.
- `element_of(slot: int) -> int`: The element the refinery in *slot* makes (ElementCatalog id).
- `set_refinery_element(slot: int, element: int) -> bool`: Sets the element the refinery in *slot* makes (one of ElementCatalog.AMMO); returns whether it changed. Turrets in its aura switch at the next feed (their charges carry over).
- `element_shots_of(slot: int) -> float`: The element charges the turret in *slot* holds (as last read, plus charges sent since).
- `set_dark(seconds: PackedFloat32Array) -> void`: Takes the GPU's dark seconds per slot (an electric enemy's EMP), read with the ammo.
- `is_dark(slot: int) -> bool`: True while *slot* is knocked out by an EMP.
- `hp_of(slot: int) -> float`: HP a built building has left (0 for blueprints).
- `is_ruin(slot: int) -> bool`
- `ruin(slot: int) -> void`: Enemies wrecked *slot*: it becomes a ruin, a blueprint again with no progress, which rebuilds like any blueprint once its placement rubble is paid again (now if the rubble is there, otherwise as soon as it is). Ammo, stores and wear are lost; XP is kept.
- `debug_complete(slot: int) -> void`: Test helper (scenario tests, MCP): finishes *slot*'s construction at once, as if the last build power arrived. A turret is built empty and asks for ammo as usual.
- `level_of(slot: int) -> int`: A turret's level (TurretLevels) or a transmitter's (RelayLevels); 0 for anything else.

## Private methods

`_update_gate`, `_is_relay_point`, `_point_name`, `_info`, `_turret_info`, `_core_info`, `_relay_info`, `_num`, `_feed_auras`, `_process`, `_update_ammo_requests`, `_update_repair_requests`, `_pay_ruins`, `_produce`, `_dispatch`, `_send_due`, `_shared_queues`, `_exit_free`, `_serve_queue`, `_serve_from`, `_queues`, `_wants_power`, `_requeue`, `_block_behind`, `_waiting`, `_generators`, `_boost`, `_ship_stores`, `_units_for`, `_wanted_units`, `_use_units`, `_queue_of`, `_wants_ammo`, `_wants_repair`, `_send`, `_launch`, `_step`, `_can_enter`, `_can_leave`, `_enter`, `_relay_dark`, `_credit_relay`, `_rebuild_network`, `_reroute_packets`, `_lose`, `_forget_in_flight`, `_move_packets`, `_by_priority`, `_deliver_power`, `_deliver_repair`, `_deliver_ammo`, `_emit_built`, `_draw`, `_draw_network`, `_default_load_colors`, `_draw_bar`

## class Packet

One packet on its way to `target` (a slot, or Network.CORE for goods), one link (leg) at a time. At each relay it picks its next link (Network.next_hops: any link one hop closer, the least busy free one) and may only start it when the link lets it in (see LinkGate); otherwise it waits at the relay.

### Properties

- `node: int`
- `next: int = Network.NONE`
- `from: Vector2`
- `to: Vector2`
- `leg_travelled: float = 0.0`
- `entered: bool = false`
- `target: int`
- `cargo: Cargo`
- `amount: float`
- `source: String`

### Methods

- `_init(at_node: int, at: Vector2, to_target: int, carries: Cargo, carried: float, from_source: String) -> void`
- `arrived() -> bool`
- `position() -> Vector2`

## In scenes and resources

- `game/main.tscn` node `Buildings` (Node2D)

## Uses

[BuildingCatalog](BuildingCatalog.md), [BuildingInfo](BuildingInfo.md), [BuildingLayout](BuildingLayout.md), [ElementCatalog](ElementCatalog.md), [FrameCosts](FrameCosts.md), [LinkGate](LinkGate.md), [Network](Network.md), [RelayLevels](RelayLevels.md), [ResourceCatalog](ResourceCatalog.md), [RunState](RunState.md), [SupplyQueue](SupplyQueue.md), [SupplyScheduler](SupplyScheduler.md), [TurretLevels](TurretLevels.md), [UpgradeCatalog](UpgradeCatalog.md)

## Used by

[AlertBoard](AlertBoard.md), [BotPlayer](BotPlayer.md), [BuildController](BuildController.md), [CursorTooltip](CursorTooltip.md), [Hud](Hud.md), [Inspector](Inspector.md), [Main](Main.md), [PlayerActions](PlayerActions.md), [StatisticsText](StatisticsText.md), [StatisticsWindow](StatisticsWindow.md), [unit_scale](unit_scale.md)

## Tested by

[ScenarioTest](ScenarioTest.md), [test_alerts](test_alerts.md), [test_bot](test_bot.md), [test_building_damage](test_building_damage.md), [test_inspector](test_inspector.md), [test_phase5](test_phase5.md), [test_refinery](test_refinery.md), [test_supply](test_supply.md), [test_supply_queue](test_supply_queue.md), [test_turret_levels](test_turret_levels.md), [test_upgrades](test_upgrades.md)
