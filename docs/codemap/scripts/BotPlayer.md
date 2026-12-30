# BotPlayer

`game/bot/bot_player.gd` · extends `Node2D`

A simple bot that plays the run (user, 2026-12-15): switch it on in a normal game and watch. It acts only through what a player can do: buying buildings where they could place them (Buildings.buy, on open ground (fog is fine, rock is not), in reach of a relay), buying upgrades (RunState) and nothing else. It is a rule-based "utility" player: every think_seconds of game time it looks at the run and takes the most urgent action it can afford.

Where it fights: the activity map (user, 2026-12-15; it replaced looking for openings in the fog picture, which found nothing once the hollow was dug wide open). Heat is the damage enemies take, where they take it, fading with time; the hot spots are its fronts. Before any fighting it rings the core with a few guns, so the first wave shows where the action is. Each front gets a transmitter chain from the core, turrets packed round the hot spot (the most on its far side from the core, toward the enemy, so the front creeps out to meet them), and a transmitter out to any pile of drops its network doesn't reach yet (transmitters pick up what lies within their link range). Generators go on the core's cold side when build power runs low. It still builds only where it can see (the fog picture, set_visibility).

Goals added after its first long run (lost in W10: no ore, flyers over the rock; user, 2026-12-15): **ore miners**, turrets against the hollow's rim away from the fronts digging a square of rock the bot marks ahead of them (2026-12-21: extractors are gone, turrets are the only miners), each moving out along its ray as the rock opens; **air defense**, a ring of guns (and pulses) round the core on the side the nests are, since flyers come straight over the rock; and **expeditions**: once home holds, a transmitter chain grows from the relay nearest the closest nest toward it (out through the tunnel; along the cocoon when the tunnel leads away), guarded by a gun or two at each relay outside the hollow, and a strike group is built in range of the nest to destroy it.

While on, it says what it last did (status label); its fronts show in the "Bot fronts" map overlay (BotLayer, draw_marks).

## Signals

- `status_changed(text: String)`: What the bot just did or is waiting for (the status label shows it).

## Properties

- `@export profile: BotProfile`: How it plays (BotProfile: turret wants, economy, air ring, expeditions). Defaults to the profile picked in the debug panel (chosen_profile), so it survives restarts.
- `@export think_seconds: float = 0.5`
- `@export max_fronts: int = 4`: At most this many fronts (hot spots on the activity map), at least front_spacing apart.
- `@export front_spacing: float = 40.0`
- `@export front_min_heat: float = 8.0`: A cell is a front once its heat reaches this and front_heat_share of the hottest cell's.
- `@export_range(0.0, 1.0, 0.05) front_heat_share: float = 0.2`
- `@export opening_guns: int = 4`: Before any fighting: this many guns round the core, this far out, to find the action.
- `@export opening_ring: float = 14.0`
- `@export front_push: float = 12.0`: Turrets go nearest the point this far past the hot spot, away from the core (toward the enemy), so the front creeps out to meet them.
- `@export opening_depth: float = 6.0`: How far past the rim a tunnel's mouth is taken to be (the expedition heads out through it).
- `@export relay_step: float = 20.0`: Spacing of the transmitter chain out to a front (under the link range).
- `@export relay_margin: float = 6.0`: A front's chain hops a link's reach less this, so the new relay still links if it lands a little off its spot.
- `@export move_cooldown: float = 60.0`: A building the bot moved stays put at least this long (game s), so fronts that flicker don't send relays and generators back and forth.
- `@export backlog_seconds: float = 20.0`: No new buildings while the blueprints still need more build power than the network makes in this many seconds (only generators, which make more of it).
- `@export_range(0.0, 1.0, 0.05) power_full_share: float = 0.5`: The pool counts as full from this share up: then turrets starved or blueprints piling up are held by refill or build rate, not by power, and another generator wouldn't help (power grid, 2026-12-23: every generator feeds the one pool, wherever it stands).
- `@export build_wait_seconds: float = 10.0`: A blueprint waiting this long while the pool is full gets a transmitter by it (its relays' build rate is what holds it up).
- `@export build_relays_max: int = 4`: No more build-rate transmitters round a waiting blueprint once this many stand in its reach.
- `@export_range(0.0, 1.0, 0.05) starved_share: float = 0.2`: Turrets waiting starved_seconds or more for ammo, as a share of all turrets, that count as build power running short (surface run 2026-12-22: the pool sat full at 96/100 while 33 of 51 turrets were empty, so the bot never built a generator).
- `@export starved_seconds: float = 3.0`
- `@export power_per_turret: float = 0.5`: Build power per second (core and generators) kept per turret: a firing turret burns about 0.8 (Riveter, Drill, Charge) to 1.6 (Sprayer), and a surge empties a magazine in ~10 s, so supply has to grow with the turrets before the fight, not after (same run: 63 turrets on 17/s).
- `@export drop_min_units: float = 10.0`: Units of loose rubble and ore a cell must hold before a transmitter goes out to it.
- `@export den_margin: float = 6.0`: Kept between a sleeping den's wake radius and the nearest new building (a den woken by accident poured 2,018 enemies onto run 15's base).
- `@export drop_tries: int = 4`: Piles it tries per think, richest first.
- `@export drop_retry: float = 30.0`: A pile it couldn't cover (no room, no link) is skipped this long (game s).
- `@export front_radius: float = 20.0`: Turrets go within this radius of the front point.
- `@export spot_retry: float = 5.0`: A search that found no room is not repeated for this long (game s), unless a building was removed or moved or a transmitter added (late in a run full fronts were searched every think).
- `@export open_lane: float = 12.0`: Front turrets past the rim line the tunnel's walls, keeping a lane this wide (px) open down its middle for enemies to walk (rather than bite through) and for the expedition's relays.
- `@export miner_pocket_degrees: float = 20.0`: An opening this close (degrees) to one of its miners is the miner's own cut, not a front.
- `@export miner_spacing_degrees: float = 45.0`: Miners keep this far (degrees) from fronts and from each other.
- `@export miner_seconds: float = 90.0`: After this long (game s) a miner has dug most of its square: it moves out by miner_step.
- `@export miner_step: float = 12.0`
- `@export miner_square: int = 13`: The square of rock marked for a miner: this wide (px), its middle this far out past the miner.
- `@export miner_reach: float = 9.0`
- `@export miner_depth: float = 48.0`: Miners go no deeper than this past the rim (px), so they don't cut through to the outside.
- `@export miner_search: float = 140.0`: Off the cave map (no rim round the core) miners look for rock this far from the core (px).
- `@export miner_rock_min: int = 6`: A patch is worth a miner when at least this many of its 25 sampled pixels are rock.
- `@export air_radius: float = 16.0`: The ring's distance from the core and the share of pulses in it (once unlocked).
- `@export_range(0.5, 1.0, 0.05) storage_at: float = 0.85`: Storage for a resource is bought once it holds this share of its cap.
- `@export min_progress: float = 8.0`: A new relay must bring the chain this much closer to the nest (px), or it heads outward.
- `@export min_hop: float = 0.65`: A new relay is at least this share of relay_step from the last (whole hops, not a clump).
- `@export strike_distance: float = 24.0`: Within this distance of the nest the chain stops and a strike group is built.
- `@export dig_width: int = 7`: In the closed cave world, while every nest is sealed, the bot marks a corridor this wide (px) from the hollow to the nearest nest and walks one turret (the digger) down it; turrets dig marked rock in their range whenever nothing else needs shooting.
- `@export dig_step: float = 8.0`: The digger moves this far along the corridor once the ground there is open.
- `@export dig_after: float = 3.0`: Seconds after switching on before it decides the world is sealed (the open read comes from the GPU about once a second; on other maps nests are open from the start).
- `@export prospect: bool = true`: In the cave world, once home holds, the bot digs out to sealed burrows and sleeping dens, one at a time, nearest first (user, 2026-12-17: they are where the special resources are; each pocket holds a deposit). It camps turrets at the corridor's end before breaking in.
- `@export burrow_gap: float = 30.0`: The corridor halts this far short of a burrow while the camp is built (a den: outside its wake circle).
- `@export break_in_gap: float = 16.0`: Breaking in, the digger stops this far short of the target: its range reaches into the pocket.
- `@export strike_gap: float = 24.0`: Strike turrets against an awake den stand about this far from it (railgun and mortar range).
- `@export dig_patience: float = 240.0`: A target the digger hasn't got closer to for this long (game s) is given up for another.
- `static chosen_profile: int = DEFAULT_PROFILE`
- `@onready status_label: Label = get_node_or_null("Overlay/Status")`: Shows the status (in the scene; absent when the bot is made in code, e.g. tests).
- `active: bool = false`
- `static stay_on: bool = false`: Stays on across restarts (R, a new map), so it can play run after run.
- `wave: int = 0`
- `expedition_note: String = ""`: Why the expedition isn't growing ("" when it is or hasn't started); in the wave summary.
- `fronts: Array[Vector2] = []`: Fronts found at the last think: the activity map's hot spots (world positions).
- `activity: ActivityMap`: Where the fighting is (main hands it down; null: no fronts, only the opening ring).
- `heat_ramp: Gradient = OverlayPalette.preset().good_to_bad`: Colors of the fighting heat it draws, few hits to hottest (BotLayer hands it the player's palette).
- `drops: ActivityMap`: Rubble and ore bits lying out past the core's pickup, units per cell (main refreshes it from GpuWorld.drops_seen); transmitters are placed to reach it.
- `caves: bool = false`: The cave world (main sets it): the bot prospects (digs out to burrows and dens) instead of sending expeditions over open ground.

## Constants

- `PROFILES: Array[BotProfile]`: The profiles the debug panel offers, in its order (game/bot/profiles/).
- `DEFAULT_PROFILE: int = 2`: Which of PROFILES plays; kept across restarts like stay_on. Greedy economy by default (user, 2026-12-15).
- `RUBBLE_PLAN: Array[int]`: Rubble upgrades, bought once the turrets wanted are placed and the reserve stays.
- `FRONT_COLOR: Color = Color(0.5, 0.9, 1.0, 0.5)`: The fronts, the piles it goes for and the expedition, in its overlay (BotLayer).

Also: `DROP_COLOR: Color = Color(0.85, 0.62, 0.3)`, `EXPEDITION_COLOR: Color = Color(1.0, 0.6, 0.9, 0.5)`, `SPOT_STEP: float = 2.0`, `SPOT_REACH: float = 100.0`

## Methods

- `_init() -> void`
- `setup(run_state: RunState, buildings: Buildings, actions: PlayerActions, center: Vector2, world_size: int, hollow: float) -> void`: Hands down the run, the buildings the bot reads and the actions it plays through.
- `set_visibility(data: PackedByteArray) -> void`: The fog picture (GpuWorld.sight_read, real even with fog off): bit 1 of each pixel's first byte is "ground seen".
- `set_nests(nests: Dictionary[int, Vector2]) -> void`: The nests on the map (slot -> position), the expedition's targets.
- `set_edge_fronts(places: Array[Vector2]) -> void`: The fronts on the map's edge enemies come from (surface runs): the side its first guns face. Unlike nests they aren't expedition targets.
- `set_open_nests(nests: Dictionary[int, float]) -> void`: The nests with a path to the core (slot -> direction); none open = dig out (see _dig).
- `set_standing_dens(positions: Array[Vector2]) -> void`: The dens not yet emptied, asleep or awake (main, once a second): prospecting targets.
- `set_dens(positions: Array[Vector2], wake_radius: float) -> void`: The sleeping dens and how close a building may come before one wakes (main, once a second).
- `set_wave(number: int) -> void`
- `summary() -> String`: One log line on how the bot stands (printed at each wave start while it plays).
- `use_profile(index: int) -> void`: Plays with PROFILES[*index*] from now on (and after restarts).
- `static profile_names() -> PackedStringArray`
- `set_active(on: bool) -> void`
- `think() -> String`: One decision: refresh the fronts, buy upgrades it can, then take the most urgent building action. Returns what it did ("" for nothing).
- `set_masks(masks: WorldMasks) -> void`: Hands down the world masks (main keeps them current from GpuWorld.masks_read).
- `static ore_plan() -> Array[int]`: Ore upgrades in the order the bot wants them: the railgun, mortar, pulse and flame unlocks, then damage and fire rate for each, then range (each bought as soon as it is affordable).
- `draw_marks(canvas: CanvasItem) -> void`: Draws what the bot sees onto *canvas* (its overlay, BotLayer; world pixels): the activity map's warm cells, the piles it goes for, its fronts (a line from the core to each hot spot and the area its turrets fill), its expedition and a ring where it last built. Nothing while it is off.

## Private methods

`_ready`, `_physics_process`, `_opening_ring`, `_build`, `_extend_chain`, `_chain_along`, `_mine`, `_mine_rock`, `_rock_spot`, `_rock_in`, `_mark_rock`, `_mark_ahead`, `_dig_kind`, `_miners`, `_diggers_home`, `_sealed`, `_reach_out`, `_dig_to`, `_is_digger`, `_walk_digger`, `_pick_dig_target`, `_mark_corridor`, `_relay_behind`, `_air_defense`, `_air_turrets`, `_away_turrets`, `_target_nest`, `_threat`, `_in_pocket`, `_expedition_tip`, `_mouth_toward`, `_expedition`, `_next_relay_spot`, `_front_toward`, `_count_turrets_near`, `_count_near`, `_open_ground`, `_wakes_den`, `_seen_area`, `_place_turret`, `_place_near`, `_find_spot`, `_spot_fits`, `_make_offsets`, `_place_generator`, `_build_rate_relay`, `_move_to`, `_can_move`, `_spare_relay`, `_drop_targets`, `_nearest_front`, `_in_lane`, `_can_place`, `_neediest_front`, `_next_turret_kind`, `_buy_upgrades`, `_cheapest_upgrade`, `_upgrade_name`, `_seen_in`, `_seen`, `_front_dir`, `_front_point`, `_front_name`, `_count`, `_count_turrets`, `_slots_of`, `_census`, `_changed`, `_say`

## In scenes and resources

- `game/bot/bot_player.tscn` node `.` (Node2D)

## Uses

[ActivityMap](ActivityMap.md), [BotProfile](BotProfile.md), [BuildingCatalog](BuildingCatalog.md), [BuildingLayout](BuildingLayout.md), [Buildings](Buildings.md), [FrameCosts](FrameCosts.md), [Network](Network.md), [OverlayPalette](OverlayPalette.md), [PlayerActions](PlayerActions.md), [ResourceCatalog](ResourceCatalog.md), [RunState](RunState.md), [UpgradeCatalog](UpgradeCatalog.md), [WavePlan](WavePlan.md), [WorldMasks](WorldMasks.md)

## Used by

[BotLayer](BotLayer.md), [DebugPanel](DebugPanel.md), [Main](Main.md)

## Tested by

[bench_bot_scenarios](bench_bot_scenarios.md), [ScenarioTest](ScenarioTest.md), [test_bot](test_bot.md), [test_fronts](test_fronts.md)
