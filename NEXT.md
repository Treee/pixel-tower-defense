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
- Tests: GUT 345/345, scenarios 22/22.

## Waiting on the user
- **Diggers:** gate them to ~L25 so rock holds early? Decide after the user's cave run (now from W3, `WaveDirector.digger_from_wave`).
- **Progression simulator** findings (DESIGN.md "Progression", "Runs and ascension"): default preset 1B at 110 h, 9 ascensions; late rings 60-70% held at the wall, last milestone gaps 15 h. Headless knobs: `-s game/tools/progression_sim_cli.gd -- key=value ...`.
- **Roster review:** the proposed turret tree, support buildings, bodies and affixes (DESIGN.md "Turret roster and enemy variety") use working names; confirm or change. Then progression step 1 (kill counter, tiers/worth, MilestoneCatalog, tech tree, HUD).
- **UI:** paused, gameplay first (user, 2026-12-17). Later: blueprints or map overlays.

## Next thing to try
- **Pack-only updates (built 2026-12-17, not pushed or run):** export no longer embeds the pck; releases carry zip + `.pck` + `-engine.exe`; the updater skips the 104 MB engine when its SHA-256 matches (DESIGN.md "Pack-only updates"). GUT 345/345. Next: push, run the workflow twice (force), check the two `-engine.exe` digests match, then install the first release from the zip and update to the second in-game: the download should be ~2 MB and `Updater:` log lines show "1 file(s)". Untested: renaming the `.pck` while the game runs (else the helper), the zip unpacking/SmartScreen. The older test build (`0.1.0-nightly.202612170000`) can still test exe-only updates against the current release `v0.1.0-nightly.202612180131` until a new release replaces it as latest.
- **Releases + one-button updater** (DESIGN.md "Releases and in-game updates"). Built and pushed: `Updater` autoload + `UpdatePanel` in settings, `export_presets.cfg` (Windows, PCK embedded), `Main.dev_tools()`, `.github/workflows/nightly.yml` (manual; plain `git clone` because the repo is SHA-256; actions/cache v5, Windows template only). First release published by the workflow: `v0.1.0-nightly.202612180131` (2026-12-18). Next: the user's end-to-end test: an older build (`0.1.0-nightly.202612170000`, in the scratchpad `export_test/builds`) should find the release and update itself; check `Updater:` lines in its godot.log. Then confirm the next workflow run has no Node 20 warning and a ~250 MB cache. Untested: check/download/swap, renaming the running exe with embedded PCK (else the PowerShell helper), SmartScreen/antivirus. Don't run a headless export in the project folder while the editor is open: export from a copy. `gh` CLI isn't installed: the user pastes workflow logs.
- **Noise rework, feel check (built 2026-12-17):** rock loud, shots quiet, stone dampens (DESIGN.md "Stream, surges and noise"). Ask the user how it plays: does digging toward a den stir it before the break-in (one extractor in the hollow gives ~0.4 against a threshold of 20; a corridor concentrates it), is a fighting burrow stirred enough? Knobs: main's `noise_per_rock`, `noise_per_shot`, `noise_rock_carry`; `Main.debug_noise()` shows noise made per source.
- **Roster, first build step (next build task):** per-enemy status buffer + a new Variant affix field and armor/shield; Armored and Shielded affixes; the turret record to 80 bytes and specs (place-as-target, level + delivery); the Cannon line (Cannon → Shredder / Concussor) as the first spec path.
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
