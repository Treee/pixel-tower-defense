# Next

Current state only, kept under 8 KB: it loads into every session. Tasks, tests and open questions live on the GitHub board. Runs, measurements and finished work go to `docs/HISTORY.md` (newest first; grep it for the backstory). The full notes from before the board are there under "2026-12-28 (NEXT.md trimmed)".

## State (2026-12-23)
- **World:** main.tscn starts on the surface (`surface_terrain.tres`); surface plan phases 1-5 done. Cave world: `cave_terrain.tres` (tests: `start_cave_game()`).
- **Fronts** (2026-12-30, #80): surface runs have no nests; the flow enters at `FrontDirector` spots on the map edge (1 by default, a front sits in a nest slot of GpuWorld as `VF_FRONT`). Caves and the blank test arena keep nests.
- **Enemies:** dens with a den boss, nests in caves. Waves 1-10 plain swarm, specials from 11, stream mode in the debug panel. Everything but bosses is 1 px (`WaveDirector.multipixels = false`).
- **Bosses and surges:** medium boss every 5 waves from W10, big every 25; HP follows `expected_dps(wave)`; they drop essence only when killed. A living boss holds surges up to `boss_hold_seconds` 60. Surge size grows with wave and kills, capped at 5x.
- **Remote build power** (2026-12-28, DESIGN.md): build on any open ground in sight; every site builds and repairs itself (5/s), the core and each transmitter in reach add 10/s. One pool feeds ammo everywhere. An EMP on a transmitter only stops its help.
- **Turrets:** Riveter/Drill/Charge/Emitter/Sprayer, element statuses, the Refinery aura. Transmitters pick up piles.
- **Overlays:** Firepower, Build speed (`PowerLayer`), Routes, Fighting heat, Bot; drawer on M, value in the cursor tooltip (hold right click, #37), active field on the minimap. Colors come from `OverlayPalette` (#71: Good to bad / Amount, presets in Settings); a layer never names its own.
- **Terrain depth:** shading, terraces, hill shadows in `light.glsl` (+0.15 ms/tick; `GpuWorld.terrain_depth` switches it). Lighting off is flat. Eyes stay at 1 level (user).
- **Black undiscovered ground** (#50, off by default; debug panel "Unexplored ground is black"): never-seen ground gives no placement, tooltips, overlays or den hints. Switch it with `Main.set_undiscovered_black`; ask `PlayerActions.is_hidden(at)` before new UI describes ground.
- **Gas vents** (2026-12-28, #42, DESIGN.md): floor pockets leak from a fixed vent for good; only an **Extractor** (#45) builds on one: it stops the leak and pays rubble straight to the core (2/s explosive, 1/s poison); the bot doesn't build them yet. Exact spots: `TerrainSettings.vents`, `GpuWorld.place_vent`.
- **UI** redesign done, paused. **Progression pacing** accepted (`progression_default.tres`).
- **Lifetime totals** (2026-12-29, #53): autoload `Lifetime` keeps kills, their worth and the multipliers apart, in `user://lifetime.cfg`. Cheats and sandbox tools stop a run's count; MCP playtests switch `recording` off.
- **Reset progress** (2026-12-30, #92): Settings, asks first; `LifetimeProgress.reset` keeps the old save as `lifetime.cfg.before_reset`.
- **Pause menu** (2026-12-30, #97): Esc with nothing to close or cancel; `PauseMenu` in the Hud, `Main._menu_open` holds the game still apart from `_paused`.
- **Pace bench is out of use** until its redo (#93, user): don't run `bench_pace`.
- **Milestones** (2026-12-29, #54): `MilestoneCatalog` ladder on lifetime worth; turrets free at 2k/5k/10k/20k, the others give tech points. Tracker top left, pop-up under the time controls. `Main.lifetime` is null in tests unless they hand one in.
- **Enemy flow** (2026-12-30, #79): on the surface and in caves the numbers follow `WaveDirector.flow_at` (points in the Inspector), not the level; the level sets toughness, kinds and bosses. Surges and dens still size by the old curve (`curve_count`). ProgressionSim doesn't know the flow.
- **Noise is off as a trial** (2026-12-30, #78): `Main.noise_on` brings it back. Nests stream at 1x, dens wake only when hit or built near.
- **Tech tree** (2026-12-29, #55): `TechCatalog`, levels in `Lifetime`, window on T; Damage, Economy, Worth, Head start, 3 levels each. For MCP playtests point progress at a throwaway file: `Lifetime.load_from("user://mcp_tech.cfg")`, then restart.
- **Tests:** GUT 509/509; scenarios 167/167 (2026-12-30). They unlock every turret (`keep_locks` tests locks; MCP: `RunState.unlock_all()`).

## What to do next
On the GitHub board, not here: https://github.com/users/Treee/projects/3 (`backlog` skill). Milestone "Kills count for something" is built (#52 to #56). Milestone "Enemies build up from one side" is under way (#61, DESIGN.md "Enemy flow"): flow (#79, built), one front on the map edge (#80, built), swells (#81); then research that adds fronts (#82) and a talk on moving between runs (#86). After that terrain (#29, #59), then dens and nests (#84). The bot gets a rules-driven redesign, to talk through first (#83).

## Known costs
- 100k buildings: frame median ~8 ms in a fight, p95 ~21. `Buildings` takes GPU levels in by slices (`level_sweep_ms`), so there ammo, wear and stores lag about a second. A wrecked building's alert takes 2-5 s there (user: fine). See it by hand: `game/tools/scale_base.tscn` (F6).
- GPU ~3.6 ms/tick on the full 1024² surface with lighting; ~4.5 ms with ~10k horde on 3 layers. Bot ~3 ms a decision at ~240 buildings.
- Enemy routes and Firepower build their picture on a worker thread (`OverlayLayer.start_build`): under 0.5 ms and about 2.5 ms (500 turrets) of a frame.
- Old cocoon code (`cocoon.glslinc`, `NEST_SETTLE_TICKS`) is used only by cocoon/open layouts.

## Lasting gotchas
- **Reading a user's run:** copy `godot.log` (`%APPDATA%\Godot\app_userdata\...\logs`) to the scratchpad first; Godot keeps 5 logs. Do MCP reads before GUT; don't run headless GUT while the user's game is open.
- **MCP input:** mouse positions are window pixels (check `get_viewport().get_canvas_transform()`), not `world_position` mode. Delayed input and `click` time out while paused: unpause or send press + release. MCP drags don't start Godot drag and drop.
- **Shaders:** a grey, empty world means a shader failed (errors in `debugger_get_log`). GLSL needs functions defined before use. Push-constant blocks are multiples of 16 bytes; the agents push is full at 128. A headless check that loads an unimported `.glsl` hangs.
- **Hazards in tests:** at 3x, fire burns out between MCP calls; read hazards at 1x.
- `debug_place` takes BuildingCatalog kinds (flame 4, transmitter 5, generator 6). Test pile: `GpuWorld.paint(cell, 0, material + units * 256)`.
- D3D12 lost the device under load; the project uses Vulkan.
- **Bot runs vary a lot** on the same seed: one run is not a trend. Whole-run bench: `-Bench -Select bench_bot -Test surface` (minutes; one at a time).
- **Digging reaches one terrace (4 levels) above the turret's own**, not by sight line (`dig_ceiling`, #33); higher marked rock says "Too high" on hover.
- **Code map:** use its own venv; the system Python's tree-sitter 0.26 crashes on our files.
- **Releases:** export from a copy, never in the project folder with the editor open. Read the build logs with `gh run view --log-failed`.
