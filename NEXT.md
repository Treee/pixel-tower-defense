# Next

Current state only. History (what was built, runs and measurements, decisions in context) is in `docs/HISTORY.md`, newest first: read it only when a question needs the backstory. Keep this file short: when an entry is done and checked, move its details there.

## State (2026-12-17)
- **World:** main.tscn is a 1024² underground cave world (`cave_terrain.tres`, CaveLayout): closed shell round the hollow, caverns, winding tunnels, burrows (nests) and dens in sealed pockets, each pocket with a small ore deposit. Rock blocks flyers; bosses crush walls and buildings but not rock; only diggers and acid break rock. The old 512² cocoon map lives on as Map tab layouts / `slice_terrain.tres`.
- **Burrows** are indestructible and dormant until their pocket opens; the level rises while all are sealed, and the first opening pours out a surge. New burrows appear sealed every 8 levels and never dig out.
- **Dens** can't be hurt (a hit or blast still wakes them); when empty they release a **den boss** whose death drops **essence shards**, siphoned by transmitters and the core. Shards and piles are never double counted (`extract.glsl` claims cells atomically).
- **Waves:** stream mode (debug panel → Spawns → Stream): levels every 60 s, surges, rests, noise from turrets/digging/building stirs nests and dens (`NoiseMap`, overlay V).
- **Bot:** digs out to the nearest burrow, prospects toward sealed burrows/dens (camps, then breaks in), play styles in `bot/profiles/`. Last runs: lost L14 (den woken early by its own camp, den HP was huge before den bosses replaced it) and L30 (level-30 boss after a long sealed stretch).
- **UI** redesign phases 0-5 done (user: "feels very good"). Scenario tests and PlayerActions in place. Best hand run: run 17 (W40, no core damage, 673 buildings).
- **Noise** (2026-12-17): rock the player breaks is the main source, shots quiet, stone dampens the spread.
- **Ten standard waves** (2026-12-17): levels 1-10 plain swarm + mediums only; specials from 11 on; den hordes limited the same way at waking (DESIGN.md "Enemies"). Untested in play: does wave 11+ ramp too hard?
- **Progression pacing accepted** (user, 2026-12-17): `progression_default.tres` (1B at 110 h, 9 ascensions, hold at the wall) is the target the real progression is built toward. Sim knobs: `-s game/tools/progression_sim_cli.gd -- key=value ...`.
- Tests: GUT 357/357, scenarios 40/40 (2026-12-21, after the refinery element choice). Scenario tests start with every turret unlocked (`keep_locks` to test locks); MCP playtests: debug panel cheat "Unlock all turrets" or `RunState.unlock_all()`.

## Waiting on the user
- **Roster, in progress (2026-12-17):** turrets redesigned from scratch (today's five were stand-ins): body × element, 6 bodies + 5 elements accepted, refinery ammo with plain fallback, turrets break rock, extractors go (transmitters pick up), hidden hazard pockets (DESIGN.md "Back to the drawing board"). Build order agreed 2026-12-18 (see "Next thing to try"); after step 1: body specs (tier 2/3, once the bodies have been played), then the enemy side to match. Then progression step 1 (kill counter, tiers/worth, MilestoneCatalog, tech tree, HUD).
- **UI:** paused, gameplay first (user, 2026-12-17). Later: blueprints or map overlays.

## Next thing to try
- **Roster build order: agreed (user, 2026-12-18; DESIGN.md "Digging and mining", "Build order").**
  1. **Step 1 built (1a 2026-12-18, 1b and 1c 2026-12-21; details in docs/HISTORY.md), feel by hand untested (user: carry over):** turrets dig marked rock and transmitters pick up within their link range; the five turrets are Riveter/Drill/Charge/Emitter/Sprayer; **extractors are gone (1c)**. Watch: the Drill's ramped damage (~4x the railgun's), the Sprayer's tiny damage with no fire until step 3, the bot still building "flames" for swarms (bot_profile mix), `DRILL_ROCK` (dig pulses ramp too; my call, ask the user). Bot after 1c (MCP, Greedy, 3x, ~3 game min): opened the first burrow, Drill digger at 82 of 93 px toward the east burrow, 3 Drill miners at the rim, W3 with no core damage, buying Pickup speed/Store size. Untested by hand: number keys now 8 = Mark, 9 = Sprayer (a saved quickbar keeps its own layout, the Extractor slot turns empty).
  2. **Step 2 built (2026-12-21), feel untested; numbers are my first pass (ask the user):** per-enemy status buffer beside the agents (`AGENT_STATUS_WORDS` 8: tick timers for Wet/Burning/Chilled/Frozen/Corroded/Poisoned + a push; `ST_*` in common.glslinc, `StatusCatalog`), effects in `agents.glsl`, sources in `turrets.glsl` (`element_hit`, `give_status`, `push_agent`). Sprayer wets (3 s) and pushes (1.5 px a hit); water wets, fire ground leaves burning; the turret record's element field drives hit statuses (`GpuWorld.set_turret_element`, kept through moves; nothing sets it in play until refineries). Enemy card/hover names statuses (ProbeResult `statuses`). `GpuWorld.debug_set_status` for tests. `test_status_scenarios.gd` (6). Untested by eye: the tints (a swarm died too fast in the MCP check). Watch: push 1.5 px/hit nearly halts a swarm in the cone. **Debug panel → Debug → "Turret element"** (2026-12-21) gives every turret (new ones too) Fire/Frost/Lightning/Acid/Poison shots for playtests before step 3 (`ElementCatalog.POISON` = 5, ammo only).
  3. **Step 3 built (2026-12-21): the Fire Refinery as an aura, magma dropped** (user; DESIGN.md "Step 3, Fire refinery as an aura"). Kind 7 (`BuildingCatalog.REFINERY`, key 0 in the default quickbar; a saved quickbar needs it dragged from the catalog C), fuel by ammo packets; `Buildings._feed_auras` on each ammo readback gives turrets in reach Fire charges (`element_delivered`/`element_changed` → `GpuWorld.add_element_shots`/`set_turret_element`; record grew to 96 bytes: `element_shots`, `element_add`); the GPU spends a charge per combat shot, plain when out. Sprayer flamethrower, Charge firebomb. Aura circle on the ghost and the hovered/selected refinery. Tests: `test_refinery.gd` (6), `test_refinery_scenarios.gd` (3). MCP check: fuel 19/20, Riveter 5 and Sprayer 2.5 charges, the Charge outside got none. **Untested by hand:** the feel, the center-pixel tint, numbers (aura 12, reserve 2, tank 20, cost 20 + 40 rubble). Bot doesn't build refineries. **Element choice built (user, 2026-12-21):** one Refinery kind, the player picks Fire/Frost/Lightning/Acid/Poison in the inspector (row of buttons; new ones start on Fire); the nearest refinery in reach decides a turret's element, only same-element refineries feed it (`Buildings.element_of`/`set_refinery_element`, `PlayerActions.set_refinery_element`, `ElementCatalog.AMMO*`). MCP check: inspector row fits, "Frost Refinery #0". Untested by hand: the non-Fire elements in a real fight. Next: mixing auras, rock-break particles (user's idea, DESIGN.md "Step 3 talk"), each element's own look (later).
  4. **Saw** (needs projectiles: the bullet prototype in `perf_prototype.tscn`).
  5. Hidden hazard pockets in CaveLayout (gas, oil, water); later Thumper, machines, more elements.
- **Releases + updater: working (user, 2026-12-17).** Pack-only releases (zip + `.pck` + `-engine.exe`, DESIGN.md "Releases and in-game updates", "Pack-only updates"): the user updated an installed build in place from Settings: only the `.pck` downloaded (engine skipped), old files removed, no antivirus warning; SmartScreen asks once (More info > Run anyway), accepted. Still to glance at: no Node 20 warning and a ~250 MB cache in the workflow log. Don't run a headless export in the project folder while the editor is open: export from a copy. `gh` CLI isn't installed: the user pastes workflow logs.
- **Noise rework, feel check (built 2026-12-17):** rock loud, shots quiet, stone dampens (DESIGN.md "Stream, surges and noise"). Ask the user how it plays: does digging toward a den stir it before the break-in (measured before 1c with an extractor: ~0.4 against a threshold of 20; a corridor concentrates it), is a fighting burrow stirred enough? Knobs: main's `noise_per_rock`, `noise_per_shot`, `noise_rock_carry`; `Main.debug_noise()` shows noise made per source.
- **The cave world by hand (user):** break the shell, mine the hollow's ore, open the first pocket. Ask about the look (knobs in `cave_terrain.tres`, "Caves").
- **A bot run with den bosses:** boss HP feel at `boss_share` 0.25; does the boss walk the bot's corridor; does the bot collect shards; mortar blasts from its camp still wake dens early.
- **Underground next steps:** perf check at 1024² in a real fight; nests fill their pocket and pour out when opened; zone tier by pocket distance; bullet prototype in `perf_prototype.tscn`; misses chip rock + hardness tiers; themes.
- **`buildings_dispatch` 80-180 ms at 550+ buildings:** reproduce it in `test_perf_scenarios.gd` first (size + full links + ammo backlog alone don't). Add one at a time: blueprints queued, repair queue, ruins, dark relays, ammo being used, the bot building. Suspects in `Buildings._dispatch`: `_queues()` copied per source, `_block_behind` → `_can_leave` rescanning every frame while links are full, `SupplyScheduler.pick` walking the tree.

## Untested
- Bot: digger blocking its own corridor once enemies pour through; pour-out after many sealed levels for a slow player; pocket deposits never mined (no rule); prospecting starving home fronts.
- Cave world: flyers in tunnels, bosses stopped by rock, a den woken while sealed, ore veins hard to see, spawns in a barely open pocket.
- PlayerActions by real mouse (place/fill/sell/relocate/walls/marks, inspector buttons).
- Mesh by eye (parallel chains, selling a middle transmitter); packets wait at a dark relay rather than route round it.
- `buildings_draw` ~5.5 ms a frame at 720 buildings.
- UI at 75% / 125-150% and 1920×1080; resolution switching (standalone run only); quickbar drag and drop, probe/enemy card, den wake circles by real mouse.
- Look by eye: night brightness, link glow, ore/den twinkle, frost tint, water ripples. Burning ground lasts ~4 s (comments suggest longer).

## Open design questions
- Mazing with buildings: leave until late-game strength is seen.
- Digging by build power: parked.
- Boss-only drops beyond essence; a storyteller; late-game sinks for rubble and ore.

## Known costs
- `network` ≤ 20 ms at 740 buildings after the mesh; `buildings_dispatch` see above; bot ~3 ms a decision at ~240 buildings; spikes ~50 ms at 350 buildings in the cave world (bot 13, dispatch 12, noise 10, bot_spots 6).
- GPU ~1.7 ms/tick with lighting (512²), ~2.4 ms at 1024² before a fight.
- Old cocoon code (`cocoon.glslinc`, `NEST_SETTLE_TICKS`) used only by cocoon/open layouts.

## Lasting gotchas
- **Reading a user's run:** copy `godot.log` (`%APPDATA%\Godot\app_userdata\...\logs`) to the scratchpad first; Godot keeps 5 logs. Do MCP reads before GUT; don't run headless GUT while the user's game is open.
- **MCP input:** mouse positions are window pixels (check `get_viewport().get_canvas_transform()`), not `world_position` mode. Delayed input and `click` time out while paused: unpause or send press + release. MCP drags don't start Godot drag and drop.
- **Shaders:** a grey, empty world means a shader failed (errors in `debugger_get_log`). GLSL needs functions defined before use. Push-constant blocks are multiples of 16 bytes; the agents push is full at 128. A headless check that loads an unimported `.glsl` hangs.
- **Hazards in tests:** at 3x, fire burns out between MCP calls; read hazards at 1x.
- `debug_place` takes BuildingCatalog kinds (flame 4, transmitter 5, generator 6). Test pile: `GpuWorld.paint(cell, 0, material + units * 256)`.
- D3D12 lost the device under load; the project uses Vulkan.
