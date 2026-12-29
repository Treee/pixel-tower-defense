---
name: playtest
description: Playtest Pixel Tower Defense in the running game through the Godot MCP toolkit, then report what happened and update the board. Use when asked to playtest, check pacing, balance or performance by playing, try a feature hands-on, or see whether a change feels right in-game.
argument-hint: "[focus, e.g. 'tower placement' or 'perf with 5000 enemies']"
---

# Playtest Pixel Tower Defense

Focus for this run: **$ARGUMENTS** (if empty, use the In progress card, else the first To test card, on the board: `backlog` skill).

Drive and observe the game only through Godot MCP tools. Never write Python or other external launch/probe scripts.

## 1. Plan (before launching)
- Read the focus and the matching checks in its GitHub issue.
- Write down in 2–4 bullets what you will watch and what a pass or fail looks like, with numbers where possible (e.g. "5000 enemies on screen: FPS stays ≥ 60").

## 2. Launch
- `editor_get_console` (errors only) first. Fix or report any errors before playing.
- `game_start` with the main scene.
- **Keep the player's lifetime totals out of it:** `get_node('/root/Lifetime').set('recording', false)` in the first setup `execute_code`, before unpausing. An MCP game is the real main scene, so its kills would count. To test milestones, point it at a scratch file instead: `.call('load_from', 'user://playtest_lifetime.cfg')`, then `.call('add_kills', n)`; delete the file afterwards.
- **Unlock every turret first** (user, 2026-12-18: tests check behavior, not progression) unless the test is about unlocks: `get_node('/root/Main/RunState').call('unlock_all')` in the first setup `execute_code`. Otherwise `debug_place` refuses locked kinds (railgun, mortar, pulse, flame) with no reason given.

## Budget (always, every playtest and every quick check; user, 2026-12-12)
The MCP toolkit was 46% of the user's usage. These limits are rules, not suggestions:
- **Batch every call.** All input for one moment goes in one `input_simulate` with an array of events (press + release pairs included); never one action per call. All reads and setup for one moment go in one `execute_code` returning an array.
- **Use the helpers:** `get_node('/root/Main').call('debug_snapshot')` for state, `get_node('/root/Main/BuildController').call('debug_place', kind, PackedVector2Array([...]))` for a whole build order (returns refused cells). Don't spell out long per-node expressions.
- **Screenshots: at most 5 per playtest**, `image_detail: "low"` by default, "mid" only to read text. Read numbers with `debug_snapshot`, not screenshots.
- **Check state only at decision points** (wave end, before buying, after a change), not on a timer: wait in fewer, longer chunks (Bash wait loop up to ~30 s, play at 3x).
- **Aim for about 20 MCP calls per playtest**, counting launch, console checks and stop. Plan the sequence before launching.
- Logic is proven by GUT tests (one headless call); playtest only feel, looks and performance.
- Run long playtests in a fresh or just-compacted session.

## 3. Game hooks
As the game is built, record here what's verified to work: the Input Map actions and their effects, the node paths and `execute_code` expressions for reading state, debug overlays and speed-up controls. Only add a hook after it's been tested.

**Perf prototype** (`res://prototype/perf/perf_prototype.tscn`, the current main scene; verified 2026-12-12):
- Actions: `agents_more` / `agents_less` (×2 / ÷2, up to 1,048,576), `toggle_flow`, `regenerate`, `brush_next` / `brush_prev`, `brush_bigger` / `brush_smaller`, `pan_*`, `zoom_in` / `zoom_out`.
- **Painting can't be driven by simulated mouse events:** the game reads the real OS mouse position. Paint by calling the brush instead: `get_node('/root/PerfPrototype/GpuWorld').call('paint', Vector2i(x, y), radius, material_id)` (ids in `pixel_material.gd`; world pixel = world position).
- Read numbers without screenshots: `get_node('/root/PerfPrototype/DebugOverlay').get('_gpu_avg_ms')` (GPU ms per sim tick, ~1 s average; `_gpu_ms` is the last tick and too noisy to compare) or `.get('stats_label').text`. Set counts directly with `get_node('/root/PerfPrototype/GpuWorld').set('agent_count', n)` / `set('turret_count', n)` (the panel's count line then goes stale; the GPU time is still right). FPS cap: `get_node('/root/PerfPrototype/DebugOverlay').get('fps_slider').set('value', 250.0)` = unlimited.
- Give agents ~12 s to reach the turret rings before measuring; numbers change as lanes get denser.
- Screenshots fail with RESPONSE_TOO_LARGE at ~1M agents (too noisy to compress); drop the agent count before taking one.
- After editing a `.glsl` from outside the editor, call `extensions_refresh` (forces a filesystem rescan and reimport) before `game_start`.

**Playable slice** (`res://game/main.tscn`, the main scene; verified 2026-12-12):
- **Debug panel and look (verified 2026-12-14):** settings and cheats through the panel's signals, with plain strings (execute_code can't parse `&'...'`): `get_node('/root/Main/DebugPanel').emit_signal('setting_changed', 'time_of_day', 0.02)` (night; ids as in `DebugPanel.TOGGLES`), `.emit_signal('cheat_pressed', 'add_ore')`; actions `toggle_debug_panel`, `toggle_lighting`, `toggle_post_fx`. A run starts paused: delayed `input_simulate` events time out until `_toggle_pause` is called. Lighting cost: compare `DebugOverlay._gpu_avg_ms` with `GpuWorld.lighting` on and off.
- **Sandbox tools (verified 2026-12-14):** tabs at `/root/Main/DebugPanel/Panel/Margin/Tabs` (`current_tab` 0 Debug, 1 Map, 2 Spawns); press buttons with `emit_signal('pressed')` (e.g. `.../Tabs/Map/Rows/NewMap`, `.../Tabs/Spawns/Rows/Buttons/Spawn`), set switches with `set('button_pressed', true)` (that emits). New map restarts the scene: re-read nodes after. Paint directly: `GpuWorld.paint(cell, radius, material + 1073741824)` (bit 30 = may overwrite bedrock; bedrock is 16). Read a world cell: `get_node('/root/Main/GpuWorld').get('_rd').texture_get_data(get_node('/root/Main/GpuWorld').get('_world_tex'), 0).decode_u32((y*512+x)*4) % 256`. The game window here is 1152x648 = the viewport, so screen = world * zoom + canvas origin. Delete test maps from `%APPDATA%/Godot/app_userdata/PixelTowerDefense/maps` afterwards.
- **Preferred:** `debug_snapshot` (rubble, ore, power x/cap, power_net, rubble_net, core, wave, phase, speed, paused, buildings built/total, turrets, last 2 wave lines) and `debug_place(kind, PackedVector2Array)` (verified 2026-12-12). Supply: `Buildings.toggle_overdrive()`, `toggle_supply_mode(relay)` (core = -2), `move_connection(relay, id, step)`, `info(slot or -2)` (a BuildingInfo; `.call('status')` for its status line); to open the inspector, click a building or the core, or box-select with a mouse drag (`input_simulate`): methods taking `Array[int]` (`_set_selection`, `show_selection`) can't be called from execute_code, which only passes untyped arrays. Older per-call forms, still valid:
- **Godot drag and drop (quickbar slots, catalog tiles) didn't start from `input_simulate`** (2026-12-16; motion events likely lack the held button). Call the slot's `_drop_data` / Quickbar `_on_dropped` instead, or leave the real drag to the user. Delayed events still time out while the run is paused.
- Place buildings with the real rules: `get_node('/root/Main/BuildController').call('select_tool', kind)` (BuildingCatalog kind: 0 gun … 3 pulse, 4 transmitter, 5 generator; 100 wall), then `.call('_try_place', Vector2(x + 0.5, y + 0.5))`. It places a blueprint (only on visible ground, check with `_can_place`); the network builds it with packets. Center 64,64, core r 4, link range 24. Inspect with `get_node('/root/Main/Buildings').get('layout').call('is_built', slot)` / `progress_of`, and `.get('network').call('path', -2, slot)` (-2 = core). Select/move: `select_tool(-1)`, then `_begin_drag(world_pos)` / `_end_drag(world_pos)` (click a turret and release elsewhere = move; start on empty ground = box select); sell with the `sell` action (`input_simulate` type `action`; a simulated Delete key didn't reach it). Start the wave: `get_node('/root/Main/WaveDirector').call('skip_break')` or the `next_wave` action.
- Read state: `[get_node('/root/Main/RunState').call('amount_of', 0), get_node('/root/Main/RunState').call('amount_of', 1), get_node('/root/Main/RunState').get('core_hp'), get_node('/root/Main/WaveDirector').get('wave'), get_node('/root/Main/WaveDirector').get('phase'), get_node('/root/Main/Hud').get('enemies_label').text]` (resources: 0 rubble, 1 ore; phase 0 break, 1 wave, 2 stopped). Typed array arguments (e.g. `Buildings.move`): `Array([0], 2, '', null)` (2 = TYPE_INT; globals aren't reachable in execute_code).
- Difficulty readout (verified 2026-12-12): `get_node('/root/Main').get('_wave_log').call('recent_lines', 6)` returns one line per wave (enemies, HP, kills, core damage, fight length, turrets, economy); finished waves are also printed (`debugger_get_log` text_filter `W[0-9]+:` regex). The next wave's plan: `get_node('/root/Main/WaveDirector').call('plan_for', n)`. The 512² slice's center is 256,256 (not 64,64); tunnel mouths change with each seed, so take a screenshot first (≈2.97 window px per world px at the start zoom). To see enemies in the tunnels: `get_node('/root/Main/GpuWorld').set('fog_of_war', false)`. Find living enemies (e.g. stuck ones): `get_node('/root/Main/GpuWorld').call('debug_living_agents', 16)` → (x, y, kind); flow view: `.set('show_flow', true)`. Survive a test without turrets: `get_node('/root/Main/RunState').set('core_hp', 100000)` (and `core_max_hp`).
- Building damage (verified 2026-12-14): `str(get_node('/root/Main/Buildings').get('_wear'))` (slot → damage taken), `.get('_ruined')`, `.get('_repair_since')`; the wave line shows `ruins n` and the burn line `repair power n` (`_wave_log.call('current').call('burn_summary')`). Jump ahead: `wave_director.set('wave', 24)` makes the next wave W25 (the running one finishes first). A closed ring needs grid spacing (6 px on one axis): diagonal circle neighbors are refused.
- Fire and acid (verified 2026-12-14): force elements on every variant with WaveDirector `element_from_wave` 1, `element_chance_per_wave` 1.0, `element_chance_max` 1.0 (set before the wave is planned). Paint long-lived hazards with the life in the high bits: `GpuWorld.paint(cell, 4, 15 + 250 * 256)` acid, `6 + 250 * 256` fire. Read their effect at 1x with a fixed `input_simulate` delay right after painting: at 3x they burn out and the core repairs the wear between calls. Count a material over the whole map roughly: `_rd.texture_get_data(_world_tex, 0).count(id)` compared with id ± 1 (other bytes add ~1,000 noise). Buildings next to the core (≤ 24 px) build without transmitters; 28 px away they never link.
- Frost, electric, sappers, bosses (verified 2026-12-14): force one element on the running wave by setting `element` on `WaveDirector.current_plan.variants[i]` and calling `GpuWorld.set_variants(current_plan.variants, current_plan.hp_scale, wave)` again; force sappers with WaveDirector `sapper_from_wave` 1 and `sapper_chance_per_wave` / `sapper_chance_max` 1.0; set `wave` to 9 so the next wave brings the first boss. Read chill/EMP frames with `_rd.buffer_get_data(_status_buf, 0, 96).to_int32_array()` against `_frame` (pairs per slot: chill, dark). Move the camera with `get_node('/root/Main').find_children('*','Camera2D',true,false)[0].set('position', Vector2(x, y))`. Expressions can't use lambdas or `a if b else c`.
- **Spawn points (verified 2026-12-21):** `get_node('/root/Main/SpawnPoints').call('add', Vector2(x, y))` (or `clear`); in the panel's spawn tools (`get_node('/root/Main/DebugPanel').get('spawn_tools')`) choose with `get_node('%Kind').call('select', k)` + `emit_signal('item_selected', k)` (EnemyCatalog: 0 Swarm, 2 Digger, 3 Flyer), `%Pixel` `button_pressed` true for horde stacks, `%Count`, `%Where` 3 (same select + emit), then `%Spawn.emit_signal('pressed')`; `%Repeat` + `%RepeatSeconds` loop it. Horde check: `GpuWorld.debug_horde(rect)` → ground/air/under counts. Hidden diggers cross ~110 px in a few seconds and die fast to Riveters.
- **Stream + noise (verified 2026-12-17):** `WaveDirector.set_stream(true)`, `BotPlayer.set_active(true)`, `Main.set_time(false, 3.0)` in one call; `Main.debug_noise()` gives the loudest cell, total, nests `[slot, px from core, noise, activity, rate]`, sleeping dens `[index, px, noise, restless]` and the surge clock. Tune live with `NestDirector`/`DenDirector` `noise_full`; overlay `NoiseOverlay.visible`.
- The user may be playing in the same window: unexpected spending or turrets are probably theirs.

General MCP facts (verified in Idle Story on Godot 4.8):
- Send player input as Input Map actions: `input_simulate` with `event_type: "action"`, a press then a release. Don't simulate raw keys; the MCP key event doesn't set physical keys reliably.
- Clicking with `click` uses **window** pixels. When the game runs embedded in the editor's Game view, the view is smaller than the project resolution, so scale game coordinates by window size / project size (a full-res `runtime_screenshot` reports the window size). While the game is paused (Engine.time_scale 0), `click` and any `delay_*_ms` time out (their timers follow time scale): send `mouse_button` press and release events without delays instead. Upgrade panel: U (`toggle_upgrades`); buy in code with `get_node('/root/Main/RunState').call('buy_upgrade', track)` (UpgradeCatalog id; needs ore: `.call('add', 1, n)`).
- `execute_code` (channel `runtime`) takes expressions only: no `var`, no `=`, no `load()`, no lambdas, no engine singletons (`Engine`, `OS`). Read several values at once by returning an array.
- `delay_after_ms` in `input_simulate` is game time and scales with any speed-up. Any single MCP call times out after 30 real seconds.
- Runtime script errors (e.g. inside lambdas) show only in `debugger_get_log`, not `editor_get_console`.

## 4. Play
- Take a snapshot every few calls (game clock, key numbers, FPS) and track how the numbers change, not just their values at one moment.
- Prefer real play to reach a state you need. If you must skip ahead by calling game functions, say so in the report.
- Act like a player at decision points and note which choices were obvious, unclear or pointless.
- Every so often, check `editor_get_console` / `debugger_get_log` with errors only.

## 5. Stop and report
- `game_stop`. Read the console one last time for runtime errors.
- Report to the user:
  - **Verdict against the plan.** Pass, fail or unclear for each bullet, with the numbers behind it.
  - **Feel.** Where it dragged, where it was trivial, which decisions mattered. Attach 1–2 screenshots if they show something.
  - **Bugs.** Steps to reproduce, and any console errors quoted exactly.
  - **Suggested knobs.** Name the constant and file to change. Don't change balance without the user's go-ahead.
- Update the board (`backlog` skill): tick the checks you did, comment the findings in a sentence or two, and make an issue for each problem. Touch `NEXT.md` only if the current state or a gotcha changed.
