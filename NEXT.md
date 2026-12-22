# Next

Current state only. History (what was built, runs and measurements, decisions in context) is in `docs/HISTORY.md`, newest first: read it only when a question needs the backstory. Keep this file short: when an entry is done and checked, move its details there.

## State (2026-12-22)
- **World:** main.tscn starts on the **surface** (`surface_terrain.tres`, SurfaceLayout): biome regions harder with distance (Meadow, Forest, Badlands, Tundra, Volcanic), real materials (trees, brush, mud, ice, snow, lava), tree crowns + cloud shadows, hazard gas pockets, den cracks. Surface world plan phases 1-5 done (DESIGN.md "Surface world and biomes", `docs/surface_world_plan.md`). The underground cave world is the Map tab layout "Underground caves" (`cave_terrain.tres`; scenario tests `start_cave_game()`); the old cocoon map is `slice_terrain.tres`.
- **Enemies:** nests and dens on open ground; dens release a den boss (drops essence shards) when empty. Waves: levels 1-10 plain swarm only, specials from 11. Stream mode in the debug panel. Pixel horde (phases A-E, layers ground/air/underground, diggers with a bulge) carries plain/element swarm, diggers and flyers (`docs/pixel_horde_plan.md`). **Single-pixel horde** (`WaveDirector.multipixels = false`): everything but bosses at 1 px.
- **Turrets:** Riveter/Drill/Charge/Emitter/Sprayer, element statuses, the Refinery aura (element picked in the inspector), bullets with momentum that chip rock, rock hardness tiers. Transmitters pick up piles; extractors are gone.
- **Bot:** play styles in `bot/profiles/`. User's surface run (Greedy): W17, 445-490 turrets by W14. My MCP surface runs all lost at W8-W11 (rubble-starved).
- **UI** redesign done (user: "feels very good"); paused, gameplay first.
- **Progression pacing accepted** (`progression_default.tres`: 1B at 110 h); the real progression is built toward it.
- **Tests:** GUT 393/393, scenarios 94/94 (2026-12-22; scenarios not rerun since the single-pixel horde). Scenario tests and playtests unlock every turret (`keep_locks` to test locks; MCP: `RunState.unlock_all()`).
- **Lighting:** building glow tops light up to `GLOW_CEILING` 1.1 (noon level; 0.8 gave no real illumination); the placement preview only darkens.

## Waiting on the user
- **Roster** (DESIGN.md "Back to the drawing board", "Build order"): body specs (tier 2/3) once the bodies have been played, then the enemy side to match, then progression step 1 (kill counter, tiers/worth, MilestoneCatalog, tech tree, HUD).
- **Pick the next thing** now the surface plan is done: the surface rubble economy (below), oil/water pockets, wind, Roster step 4 (Saw), a Thumper for the underground layer.
- **Asks with numbers to tune** (all my first pass):
  - Surface: Forest cover 53% (asked ~60%), cloud strength 0.3, crown reveal radius (5-10 px, cursor 14 px), tree density, brush/mud amounts, den crack strength (maybe too clear), pocket amounts per biome, trample chance (1%).
  - Horde: element death chance (10-20%) and colors, dig speed (`DIG_DPS`) and the digger violet, flyer speed/flocking, Charge shock size, Sprayer push.
  - Turrets: `DRILL_ROCK`, `MISS_CHIP` 0.25, hardness HP 2/4/12, bullet fade length, refinery numbers (aura 12, reserve 2, tank 20, cost 20 + 40 rubble).
  - Noise: does digging toward a den stir it, is a fighting burrow stirred enough (`noise_per_rock`, `noise_per_shot`, `noise_rock_carry`).
- **Show the user:** the horde's textured look vs plain, the shockwave and status tints.

## Next thing to try
- **Surface economy for the bot:** MCP runs (Greedy, 3x, e.g. seed 9218256) lose at W8-W11: income +13/+18/+32 in W1-W3, power sits full, kills trail the wave. Look at kill piles far from transmitters (nests 150+ px out) and the bot's "stuck: no open ground a hop on" at W9. Then a bot run with single-pixel waves (too easy or too hard without multipixels?).
- **CPU spikes left:** `noise` was ~14 ms each step in game; now ~2.6 ms headless (was 7.6: spread passes 5 → 2 and one flow per edge, openness refresh every ~8 s), not yet read in a game; `network` rebuild ~17 ms when a transmitter is wrecked or finished. Dispatch is fixed (worst 9.3 ms in the perf scenario) but not checked in a long bot run.
- **Non-square maps** (user, later): shaders mostly take `ivec2 size`; the GDScript side uses one `world_size` everywhere.
- **Releases:** working (`actions/cache@v5` runs on Node 24; the ~250 MB cache is the Godot editor plus the Windows template, as expected). Export from a copy, never in the project folder with the editor open. No `gh` CLI: the user pastes logs.

## Untested
- Surface by eye: cloud shadows, Tundra snow caps, Meadow crowns, crowns at night, charred crowns in a wildfire, cursor reveal by real mouse, placing under crowns, ice steering, agents snagging between trunks, beams boring trunks, pocket stains after the recolor, pockets under crowns, a gas pocket blowing up a base, the bot building on pockets; cost of brush painting (full canopy rebuild a stroke) and of the generator's pocket checks.
- Lighting: the placement preview's new look, a night fight with fire/blasts on top, transmitters healing in a real fight.
- Horde: fighting a stream by hand, element streams (EMP stun-lock?), dim colors at low counts, diggers tunneling toward a base, flyers over a walled base, GPU cost with many hidden diggers, the stack hover tooltip by real mouse; the Riveter lets 135 of a 400 stream through.
- Turrets by hand: Drill/Sprayer feel, status tints, refinery feel and non-Fire elements, dirt/hard rock look, chokepoint erosion; number keys 8 = Mark, 9 = Sprayer.
- Bot: refineries never built, pockets unknown, digger blocking its own corridor, den bosses (HP feel, shards collected, mortar camps waking dens early), prospecting starving home fronts.
- Cave world: flyers in tunnels, bosses stopped by rock, spawns in a barely open pocket, ore veins hard to see.
- By real mouse: PlayerActions (place/fill/sell/relocate/walls/marks, inspector), quickbar drag and drop, probe/enemy card, core color picker, spawn point right-click and repeat.
- Mesh by eye (parallel chains, selling a middle transmitter); packets wait at a dark relay rather than route round it.
- UI at 75% / 125-150% and 1920×1080; resolution switching (standalone only).
- Look by eye: link glow, ore/den twinkle, frost tint, water ripples.

## Open design questions
- Mazing with buildings: leave until late-game strength is seen.
- Digging by build power: parked.
- Boss-only drops beyond essence; a storyteller; late-game sinks for rubble and ore.

## Known costs
- `network` ≤ 20 ms at 740 buildings; `buildings_draw` ~5.5 ms at 720 buildings; bot ~3 ms a decision at ~240 buildings (~13 ms spikes late).
- GPU ~3.6 ms/tick on the full 1024² surface with lighting; ~4.5 ms with ~10k horde alive on 3 layers.
- Old cocoon code (`cocoon.glslinc`, `NEST_SETTLE_TICKS`) used only by cocoon/open layouts.

## Lasting gotchas
- **Reading a user's run:** copy `godot.log` (`%APPDATA%\Godot\app_userdata\...\logs`) to the scratchpad first; Godot keeps 5 logs. Do MCP reads before GUT; don't run headless GUT while the user's game is open.
- **MCP input:** mouse positions are window pixels (check `get_viewport().get_canvas_transform()`), not `world_position` mode. Delayed input and `click` time out while paused: unpause or send press + release. MCP drags don't start Godot drag and drop.
- **Shaders:** a grey, empty world means a shader failed (errors in `debugger_get_log`). GLSL needs functions defined before use. Push-constant blocks are multiples of 16 bytes; the agents push is full at 128. A headless check that loads an unimported `.glsl` hangs.
- **Hazards in tests:** at 3x, fire burns out between MCP calls; read hazards at 1x.
- `debug_place` takes BuildingCatalog kinds (flame 4, transmitter 5, generator 6). Test pile: `GpuWorld.paint(cell, 0, material + units * 256)`.
- D3D12 lost the device under load; the project uses Vulkan.
