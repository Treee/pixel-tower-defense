# Next

Current state only. History (what was built, runs and measurements, decisions in context) is in `docs/HISTORY.md`, newest first: read it only when a question needs the backstory. Keep this file short: when an entry is done and checked, move its details there.

## State (2026-12-17)
- **World:** main.tscn is a 1024² underground cave world (`cave_terrain.tres`, CaveLayout): closed shell round the hollow, caverns, winding tunnels, burrows (nests) and dens in sealed pockets, each pocket with a small ore deposit. Rock blocks flyers; bosses crush walls and buildings but not rock; only diggers and acid break rock. The old 512² cocoon map lives on as Map tab layouts / `slice_terrain.tres`.
- **Burrows** are indestructible and dormant until their pocket opens; the level rises while all are sealed, and the first opening pours out a surge. New burrows appear sealed every 8 levels and never dig out.
- **Dens** can't be hurt (a hit or blast still wakes them); when empty they release a **den boss** whose death drops **essence shards**, siphoned by extractors and the core. Shards and piles are never double counted (`extract.glsl` claims cells atomically).
- **Waves:** stream mode (debug panel → Spawns → Stream): levels every 60 s, surges, rests, noise from turrets/extractors/building stirs nests and dens (`NoiseMap`, overlay V).
- **Bot:** digs out to the nearest burrow, prospects toward sealed burrows/dens (camps, then breaks in), play styles in `bot/profiles/`. Last runs: lost L14 (den woken early by its own camp, den HP was huge before den bosses replaced it) and L30 (level-30 boss after a long sealed stretch).
- **UI** redesign phases 0-5 done (user: "feels very good"). Scenario tests and PlayerActions in place. Best hand run: run 17 (W40, no core damage, 673 buildings).
- **Noise** (2026-12-17): rock the player breaks is the main source, shots quiet, stone dampens the spread.
- **Ten standard waves** (2026-12-17): levels 1-10 plain swarm + mediums only; specials from 11 on; den hordes limited the same way at waking (DESIGN.md "Enemies"). Untested in play: does wave 11+ ramp too hard?
- **Progression pacing accepted** (user, 2026-12-17): `progression_default.tres` (1B at 110 h, 9 ascensions, hold at the wall) is the target the real progression is built toward. Sim knobs: `-s game/tools/progression_sim_cli.gd -- key=value ...`.
- Tests: GUT 348/348, scenarios 31/31 (2026-12-21, after the roster reshape 1b). Scenario tests start with every turret unlocked (`keep_locks` to test locks); MCP playtests: debug panel cheat "Unlock all turrets" or `RunState.unlock_all()`.

## Waiting on the user
- **Roster, in progress (2026-12-17):** turrets redesigned from scratch (today's five were stand-ins): body × element, 6 bodies + 5 elements accepted, refinery ammo with plain fallback, turrets break rock, extractors go (transmitters pick up), hidden hazard pockets (DESIGN.md "Back to the drawing board"). Build order agreed 2026-12-18 (see "Next thing to try"); after step 1: body specs (tier 2/3, once the bodies have been played), then the enemy side to match. Then progression step 1 (kill counter, tiers/worth, MilestoneCatalog, tech tree, HUD).
- **UI:** paused, gameplay first (user, 2026-12-17). Later: blueprints or map overlays.

## Next thing to try
- **Roster build order: agreed (user, 2026-12-18; DESIGN.md "Digging and mining", "Build order").**
  1. **1a built (2026-12-18), feel untested:** idle turrets dig marked rock (`turrets.glsl` "Digging": exposed face by sight ray, last direction kept in the record's `ore` field; gun chips, rail bores marked-only, mortar cracks the face area, pulse cracks every exposed marked pixel in range, flame doesn't dig; a shot of ammo each). Rock wears in its life byte (`ROCK_HP_*`, `ROCK_WEAR_PER_HP` in common.glslinc; cracks drawn) and breaks into a 1-unit pile. Transmitters gather piles within the link range (`extract.glsl`, `GpuWorld.link_range`) into a store (catalog MAGAZINES/AMMO_PER_PACKET) and ship it like extractors (`Buildings._ship_stores`, flow source "Transmitters"). Scenario tests `test_dig_scenarios.gd`. **Railgun penetration (user, 2026-12-18):** combat and dig beams share one rule: rock power = damage × `RAIL_ROCK_POWER` (6) fading to 0 at the beam length, each bored pixel dearer by `RAIL_DISSIPATE` (0.5); leftover power wears the next pixel. One shot bores 1-3 px; worn rock keeps its wear, so over many shots the tunnel reaches the beam length, never beyond. Unmarked rock behind targets is bored on purpose (railguns pierce). Rubble per ammo accepted for now (user: upgrades close the gap). Measured in 15 s on a marked block: pulse 36, mortar 21, rail 12, gun ~11. Feel by hand still untested. **1b built (2026-12-21), feel untested:** player names Riveter/Drill/Charge/Emitter/Sprayer (code ids stay GUN/RAIL/MORTAR/PULSE/FLAME; old quickbar names load via `QuickbarLayout.RENAMED`). Turret record 64 -> 80 bytes (`target`, `ramp`, `element` reserved for step 2, `spare`). **Drill:** range 16 (sight 25), a 0.2 pulse every 0.1 s, keeps its target while valid, ramps 1x -> 4x over 3 s (`DRILL_RAMP_*`), pierces the line and bores by the rail rule; dig pulses ramp too while it keeps drilling rock (`DRILL_ROCK`; my call, ask the user). Magazine 60, 12 a packet. **Sprayer:** the flame's cone with 0.25 area damage and water instead of fire (`wet()`; sprayed water has life 30 and dries in ~3 s, `WATER_DECAY` in world_step; map water has life 0 and stays); digs like a weak Riveter. Flame fire code kept, unused, for the Fire ammo. Dig in 15 s on the test block: Drill 44 (standing close), Emitter 36, Charge 21, Riveter ~18, Sprayer 1. Watch: the Drill's ramped damage (~4x the railgun's) and the Sprayer's tiny damage with no fire until step 3; the bot still builds "flames" for swarms (bot_profile mix). **1c** extractors removed once the bot's diggers/miners/corridor marking no longer lean on them.
  2. **Per-enemy status buffer** (wet, burning, frozen, corroded, poisoned; agents are 32 bytes today with no status) and a bigger turret record (64 bytes, full) with an element field.
  3. **Refineries + elemental ammo**, plain fallback; **Fire first** (talk magma through before building it), then Lightning.
  4. **Saw** (needs projectiles: the bullet prototype in `perf_prototype.tscn`).
  5. Hidden hazard pockets in CaveLayout (gas, oil, water); later Thumper, machines, more elements.
- **Releases + updater: working (user, 2026-12-17).** Pack-only releases (zip + `.pck` + `-engine.exe`, DESIGN.md "Releases and in-game updates", "Pack-only updates"): the user updated an installed build in place from Settings: only the `.pck` downloaded (engine skipped), old files removed, no antivirus warning; SmartScreen asks once (More info > Run anyway), accepted. Still to glance at: no Node 20 warning and a ~250 MB cache in the workflow log. Don't run a headless export in the project folder while the editor is open: export from a copy. `gh` CLI isn't installed: the user pastes workflow logs.
- **Noise rework, feel check (built 2026-12-17):** rock loud, shots quiet, stone dampens (DESIGN.md "Stream, surges and noise"). Ask the user how it plays: does digging toward a den stir it before the break-in (one extractor in the hollow gives ~0.4 against a threshold of 20; a corridor concentrates it), is a fighting burrow stirred enough? Knobs: main's `noise_per_rock`, `noise_per_shot`, `noise_rock_carry`; `Main.debug_noise()` shows noise made per source.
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
- `debug_place` takes BuildingCatalog kinds (flame 4, transmitter 5, generator 6, extractor 7). Test pile: `GpuWorld.paint(cell, 0, material + units * 256)`.
- D3D12 lost the device under load; the project uses Vulkan.
