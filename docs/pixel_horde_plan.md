# Plan: the pixel horde in GpuWorld (2026-12-21)

Bring the pixel horde look test (`prototype/pixel_horde/`) into the game's GPU world. The plain
Swarm (1 px, today an agent) becomes per-pixel stacks. Mediums, diggers, flyers, bosses and den
bosses stay agents for now. Decisions are in DESIGN.md, "The enemy as an opponent".

## Where it lives
- **`prototype/perf/horde_layer.gd` HordeLayer** (RefCounted, owned by GpuWorld). It holds the
  horde's buffers and pipelines and records its passes into GpuWorld's compute list, on the render
  thread like everything else. GpuWorld is already about 2000 lines, so the horde gets its own
  script and the prototype's PixelHordeField code moves into it. It is turned on by an export,
  `GpuWorld.pixel_horde`, off until phase D.
- **`shaders/horde.glsl`**: one shader with a pass per mode, as in the prototype (propose, accept,
  apply, render, paint). It includes `common.glslinc` for materials, rock and statuses.

## The cell (one `uint` per world pixel, two copies for ping-pong)
| bits  | field | notes |
|-------|-------|-------|
| 0-7   | count | 0-255; a cap per kind (plain 255, specials smaller) |
| 8-11  | kind  | plain now, element kinds in phase E |
| 12-15 | tier  | the nest-upgrade level (later); only same kind + tier merge |
| 16-31 | wound | damage taken by the top enemy, as a fraction of its HP (1/65536 steps) |

The wound is kept as a share of HP, not absolute HP, so a change to a kind's HP table never breaks
the stacks already out there. Kind and tier pick the HP, resists, core damage, bite and salvage
from a small table uploaded from EnemyCatalog and the wave's HP scale.

At 1024², each buffer is 4 MB: two cell copies, intent, accepted, damage and status come to about
24 MB.

## Passes per tick (after the agents pass, before turrets)
1. **Propose.** Each stack picks a neighbor down the game's flow field (`dist`, sampled
   bilinearly so pixels inside one flow cell still spread out), with jitter and a push toward
   emptier pixels. The amount moved now grows with the stack (`ceil(count × move_share)`), so a
   stack of 255 can drain. The intent's amount field widens to 8 bits.
2. **Accept.** Each target takes what fits (same kind and tier only). Rock blocks. Buildings
   block when `buildings_block` is on, and a blocked stack bites the building instead (through
   `building_damage` + `occupancy`, like agents).
3. **Apply.**
   - **Moves:** movers always leave the wounded top enemy behind, so moves never split a wound.
   - **Damage:** this tick's damage becomes kills (wound carries over: one big hit kills several).
     Each kill adds to the stats and heat and drops rubble straight into the ground under it,
     without debris particles (mass kills would flood the 16k debris slots). A few kills still
     throw a particle for the look.
   - **Spawns and core:** spawns come in from nest and den sources. Stacks inside the core radius
     hit the core, per enemy of the kind's core damage.
4. **Render.** Brightness by count on a log scale (8 and 255 look different), kind colors, hidden
   under fog (`vis`), drawn into `color_out` before turrets and bullets draw on top.
5. **Bins for targeting.** Apply also fills a coarse grid (16 px bins, like the agent bins): count
   per bin plus the bin's front pixel (the lowest distance to the core, via `atomicMin` on
   distance << 20 | pixel). Turrets read these instead of scanning pixels.

## Hitting the horde
All damage goes into a per-pixel **damage buffer** (thousandths of HP, `atomicAdd`), with resist
applied at hit time (the hitter reads the cell's kind). Apply turns it into kills on the next tick.
- **Riveter bullets** (`bullets.glsl`): the bullet's march stops at the first horde pixel and hits
  that stack.
- **Drill beam**: `rail_beam` walks the ray, damaging every stack it crosses (pierce).
- **Area hits:** one list for the Charge's blast, the Emitter's pulse and the Sprayer's cone. Each
  entry holds the shape (circle or cone), damage, damage type, element, push and the tick it
  started. It grows from today's `Blasts` ring. Apply checks each **occupied** pixel against the
  live entries, and empty pixels return at once. If 128 entries per pixel costs too much, cull by
  tile.
- **Targeting:** the nearest bin with a count, aimed at its front pixel. Bosses and agents keep
  their own targeting, and a turret picks whichever is closer.

## Push and shockwaves (what makes the explosion idea work)
An area entry with push turns into a **shockwave** for a short time (about 0.3-0.6 s): a ring
growing from the center. While the ring passes a pixel, Propose moves the stack outward, away
from the center: most of the stack at once, and possibly several pixels per tick. Accept still
caps every target, so nothing is lost: a stack pushed into a full pixel or into rock stays put,
and a hard push into rock deals crush damage (a knob). After the wave the flow field pulls the
horde back in, so a blast in a dense horde leaves a hole that refills. Pushed stacks pile up at
the ring's edge, which should read well. The Sprayer pushes in a cone the same way, weaker and
steady.

## Statuses (wet, burning, chilled, frozen, corroded, poisoned)
Each pixel gets one status word: four 8-bit timers, or two `uint`s if all six are needed.
**Statuses stay on the ground (user, 2026-12-21):** a hit gives its status to the pixels it
lands on, and the timer runs down there; every stack standing on such a pixel takes the effect
(a frozen pixel holds its stack still, burning and poison deal damage over time to the whole
stack, chilled slows its moves). Stacks don't carry statuses when they leave. This keeps the
effects per pixel, with no merging when stacks meet. Same status ids as the agents
(`hit.glslinc`), so the elements and refineries work the same on both.

## Phases (each one ends with a check)
- **A. Moving horde, no damage.** HordeLayer, cell, propose/accept/apply on the game's flow field,
  rock and building blocking, bites, core hits, render under fog, debug spawn (Spawns tab: "Pixel
  swarm"), `alive`/`core` stats. Check: MCP look in the cave world, plus a perf scenario at 1024²
  with 20k and 200k alive.
- **B. Damage and kills.** Damage buffer, wound, HP table, bins, the Riveter, Drill, Charge,
  Emitter and Sprayer hitting stacks, kills/rubble/heat/XP, and conservation (spawned = alive +
  core + killed). Check: scenario tests (each turret kind vs a horde stream; conservation; one
  blast kills several), plus a unit test for the cell pack/unpack and wound maths on the CPU side.
- **C. Push and statuses.** Shockwaves from the Charge, the Sprayer's cone push, statuses
  traveling with stacks, elements from refineries. Check: scenario tests (a blast empties a
  radius, then it refills; frozen stacks hold still), plus an MCP look at a blast in a dense
  horde.
- **D. The swarm switches over.** Waves, nests and dens send Swarm into the horde instead of
  agents (`set_variants` routing). Probe and hover read stacks ("Swarm ×37"). The bot's fronts
  still come from heat. `pixel_horde` goes on in main.tscn. Agent swarm scenario tests move to
  horde helpers (`spawn_horde(count, offset)`). Check: full scenario run, a bot run, a hand run.
- **E. Element kinds, diggers and flyers** (answers in DESIGN.md "Phase E answers", 2026-12-21; no
  tiers). Kinds: 0 plain (255), 1-4 fire/frost/electric/acid walkers (32), 5 digger (16), 6 flyer (64).
  Element death effects by chance per kill, rising with stack fullness. Diggers on their own field
  (rock and buildings a little dearer than open ground), wearing rock/biting buildings in their way
  faster the fuller the stack. Flyers in an air layer of their own over walls and buildings, hornet
  buzz, straight at the core; rock blocks them. Check: scenarios (a digger stack cuts a tunnel; a
  flock crosses a wall ring; fire pixels light some ground, not all), an MCP look at the colors.

## Answered (user, 2026-12-21)
- **Mediums leave the horde; diggers and flyers join it.** Diggers and flyers become horde kinds
  with a small stack cap and their own movement rules (phase E). Enemies larger than a pixel are
  agents (bosses too); the medium kind gets a generic name for "bigger than a pixel": **multipixel**.
- **Overkill:** yes, leftover damage kills the next enemy in the stack, for every hit.
- **Statuses stay on the ground** where they were given, for their duration; stacks take them as
  they move over the pixel. This replaces "statuses travel with the movers" above: phase C keeps
  a per-pixel status word that ticks down on its own and is applied to whatever stands there.
- **No crush damage** when a shockwave slams a stack into rock: push only.

## Phase A as built (2026-12-21)
- `prototype/perf/horde_layer.gd` HordeLayer and `shaders/horde.glsl` (spawn, propose, accept,
  apply, render). One cell buffer (moves are read and written in separate passes, so no
  ping-pong), intent and accepted buffers, a 4-word stats buffer.
- Intent: dir bits 0-2, amount 3-10, group (kind + tier) 11-18, valid bit 31. A stack sends
  `ceil(count × move_share)` (capped by the target's room); movers leave a wounded top behind.
- The per-pixel path distance is the flow field sampled bilinearly over its open cells
  (× cell_px). A stack whose way down is a building presses on it and bites it (bite × count per
  second) instead of moving.
- Passes run only while stacks are alive (plus a few ticks after a spawn), so `pixel_horde` is on
  in main.tscn at no cost. Debug spawn: Spawns tab, Kind Swarm + "Pixel horde" box (click
  spawning or at the known nests and dens); `GpuWorld.spawn_horde(at, count)`,
  `GpuWorld.debug_horde()`.
- Measured (`test_horde_scenarios.gd`, RTX 2080, 1024²): **0.2 ms/tick of GPU at 20k and at 200k
  alive** (the full-map passes cost the same whatever the count). Active tiles not needed yet.

## Phase B as built (2026-12-21)
- **Damage pass** (`MODE_DAMAGE`, first each tick): the per-pixel damage buffer (thousandths of
  HP, resist applied by the hitter from the cell's kind) plus the ground under the stack (blast
  20/s × blast resist, fire 2/s × fire factor, poison 0.8/s, every enemy in the stack) is added
  to the top enemy's wound; it kills one enemy per HP covered, the rest wounds the next. Kills go
  into the horde's stats and the game's kill counter (`stats[1]`), heat into the activity cells,
  rubble and ore bits straight into the ground as piles (no debris particles yet). Blast and fire
  damage earns the Charge that fired it XP (`blast_credit`, as for agents).
- **Area hits use the world, not an area list** (deviation from the plan above): the Charge's
  blast already lives in the world as `M_BLAST` cells and firebombs as fire, so the damage pass
  reads the ground. The Emitter and Sprayer hit pixels directly. An area list comes back with
  shockwaves in phase C if needed.
- **Kind table** (`HordeKind`, 48 bytes × 16, `HordeLayer.kind_bytes` from an EnemyVariant):
  HP, resists, fire factor, worth, ore drop, core damage, bite. Kind 0 follows the wave's HP
  scale (`GpuWorld.set_variants` → `set_horde_kind`). Bite and core damage moved off the push.
- **Bins** (16 px, filled in APPLY, one atomic per 8×8 workgroup): count + front pixel (closest
  to the core). Cleared every tick, so they are empty whenever the passes don't run.
- **Hitters** (`horde_hit.glslinc`, bindings 25-28 in turrets and bullets; `TF_HORDE`):
  targeting takes the closest bin front by the agent rules (range at tier, seen, sight checks);
  closest rule compares it with the best agent, strongest rule uses it only with no agent. The
  Riveter's bullets stop at the first stack on their path (instant shots hit the front pixel);
  the Drill's beam hits every stack on its line and ramps while it holds the horde
  (`HORDE_TARGET`); the Emitter pulses every seen stack in its ring (area: every enemy); the
  Sprayer's cone hits every seen stack row by row (area) and wets or lights the ground under 15%
  of them; the Charge aims at the front and its blast does the rest.
- **Look switch**: `GpuWorld.horde_look` (Smooth / Textured), debug panel "Pixel horde: textured
  look". Textured: per-pixel grain re-rolled every ~8 ticks, gaps in sparse stacks, dark edge.
- Tests: `test_horde_cells.gd` (8: pack/unpack, wound maths, kind record, the three shaders
  compile), `test_horde_scenarios.gd` +3 (each turret kind kills ≥20 of a 400 stream with XP and
  conservation; gun + emitter vs 1500, rubble picked up, conservation; a Charge killed 21 in one
  tick). Perf unchanged: 0.36 ms/tick at 200k alive.

## Phase C as built (2026-12-21)
- **Ground status buffer** (`HordeLayer.STATUS_WORDS` 2 per pixel, binding 18 in horde.glsl, 29 in
  turrets and bullets; layout in `horde_common.glslinc`): status k is byte k % 4 of word k / 4, in
  ticks (8 bits, up to 4.25 s); word 1 bytes 2-3 hold a push (ticks, direction, strong bit). The
  damage pass ticks every timer down, wets stacks standing in water, lets wet put burning out,
  and deals burning (1/s × fire factor, not on fire) and poisoned (0.6/s) to every enemy on the
  pixel. Propose: frozen holds still (pushes too), chilled moves half as often.
- **Elements on horde hits** (`horde_element` in `horde_hit.glslinc`): every hit gives the shot's
  status to the pixel it lands on, by the agents' rules (fire on dry ground burns, frost chills or
  freezes wet ground, acid corrodes, poison poisons, lightning ×1.5 on wet); corroded ground takes
  ×1.25. Bullets now carry their element onto stacks too (they didn't in phase B).
- **Pushes are stamped on the ground, not an area list** (deviation): the Charge stamps an outward
  strong push on every pixel within 4× its blast radius for 15 ticks (`SHOCK_SCALE`,
  `SHOCK_TICKS` in turrets.glsl); propose moves 80% of a pushed stack a pixel along it each tick
  (or to a side neighbor when that is blocked; a stack that can't move doesn't walk in). Stacks
  pushed onto stamped pixels keep going, so a hole opens and the crowd piles at its edge, then
  the flow field refills it. The Sprayer (water) wets every stack it hits for 3 s and stamps a
  weak push away from the nozzle until its next shot: 25% of the stack, a quarter of the ticks
  (about 4 px/s back against about 7 px/s walking: the stream nearly halts).
- Render tints a stack by its ground's strongest status (the agents' tints).
- Debug: `GpuWorld.debug_set_horde_status(rect, status, seconds)`, `debug_horde_shock(at, r)`,
  `debug_horde_status(rect)` (pixels per status, "pushed", "shock").
- Tests (`test_horde_scenarios.gd` +3): frozen stacks held still (1431 of 1431) and walked on
  after the thaw; a shockwave in a stream took the blast point from 1234 to 12, refilled to 1467
  2.5 s later; frost bullets chill, an acid Emitter corrodes, the Sprayer wets and pushes, the
  Charge stamps a shockwave. All 9 horde scenarios pass.
- Watch: in "one blast kills several" the most kills in one tick rose from 21 (phase B) to 248;
  likely the shockwave packing stacks to the cap where the next blast lands. Statuses only tick
  while the horde passes run (no stacks alive = timers wait).

## Phase D as built (2026-12-21)
- **Routing in GpuWorld** (`routes_to_horde`): plain Swarm (1 px, no element, no affix, not still,
  no essence) goes into the horde; everything else stays agents (element Swarm until phase E).
  `queue_spawns` (waves, stream) splits a slot's count over the current sites' nests (each must
  be placed and open; else the share falls back to agents, as on the old open maps), or puts it at
  `spawn_at` in SpawnMode.POINT. `queue_den_spawns` sends it round the group's den
  (`_den_of_group`). `spawn_custom` (sandbox, scenario `spawn`) stays agents: the Spawns tab's
  "Pixel horde" box and `ScenarioTest.spawn_horde(count, offset)` give stacks.
- **Spawn rings** (`HordeLayer.SpawnRing`, `MODE_SPAWN_AREA` + `MODE_SPAWN`): a ring just outside
  the structure's body (inner = size / 2 + 1, at least `HORDE_NEST_RING` 5 px wide, wider for big
  batches, `ring_radius`). A counting pass first counts the ring's open pixels (per-ring counters
  after the stats words, at most `MAX_SPAWN_RINGS` 32 a tick, the rest wait), so rock in the ring
  doesn't swallow enemies. Batches for one spot in one tick share a ring.
- **Kind 0 is the wave's plain Swarm** (its level for the hover); den Swarm uses it too (dens wake
  at the wave's HP scale, so the HP matches within a few levels).
- **Alive**: `tick_stats` alive = agents + `horde_alive`, so the wave director waits on stacks
  too; `GpuWorld.agents_alive()` gives agents alone. Destroyed structures leave
  `structure_positions`.
- **Hover**: probe.glsl finds the nearest seen stack within 4 px (words 23-25: cell, pixel, ground
  statuses); `ProbeResult.stack`; `WorldText.stack` ("Swarm ×37 · Lv 3", HP each and in the stack,
  top one's wound, statuses). Order: nest, agent, stack, den, ground. Stacks can't be followed
  (no card).
- **Bullets hit stacks beside the path** too (the path pixel and its 4 neighbors): a lone pixel
  moved while the bullet flew, and a gun killed 3 of 5 lone stragglers.
- **Bug fixed**: the occupancy, vis, sight and memory textures were made without data; the next
  game in a process (scenario runs) read the last one's buildings, and the horde stood still
  pressing on phantom buildings. Cleared once at creation.
- **Rename**: `EnemyCatalog.MEDIUM` → `MULTIPIXEL` ("Multipixel").
- Tests: GUT 370 (probe stack decode, stack text, routing rule, ring radius); horde scenarios 12
  (+3: a wave's Swarm pours out of its nest as stacks while multipixels stay agents, 398 of 400;
  horde counts as alive for the waves; a den's Swarm pours out round it, 295 of 300); combat
  scenarios now fight horde Swarm. Full run 56/57: the known flaky burning-ground test.
- MCP bot check (cave world, Greedy, 3x, to W8): burrow 0 opened, 566 Swarm came out as stacks,
  565 killed at the mouth by the bot's turrets, none at the core; no errors.

## Phase E as built, part 1: element kinds (2026-12-21)
- **Kinds = element ids:** plain 0, fire 1, frost 2, electric 3, acid 4 (`HordeLayer.kind_for`,
  `KINDS_USED` 5). `routes_to_horde` now takes 1 px Swarm with any of the four elements (no affix).
  Element diggers/flyers/multipixels stay agents.
- **Kind table** grew `cap` (plain 255, element 32: `HordeLayer.cap_of`) and `color` (rgba8; the
  element's color with saturation raised to 0.75, `HordeLayer.kind_color`: the agents' blend with
  the Swarm's red came out muddy for frost and electric). `cap_of(group)` in horde.glsl caps spawn,
  moves, accepts and the brightness scale; `max_stack` (debug knob) still caps everything.
- **Loading:** `set_variants` loads all five kinds each wave (the wave's own Swarm of that element,
  else one made at the wave's level), so a den's element Swarm always has numbers.
- **Death effects by chance** (`death_effect` in the damage pass): each kill 10%, up to 20% from a
  full stack, at most one effect per pixel per tick: fire ground or acid pool (a swarm's splash),
  EMP (radius 6). **Frost aura**: a frost stack marks buildings within 7 px chilled every 6 ticks
  with a chance by fullness (at least 25%). The agents' splash/EMP/chill code moved to
  `element_effects.glslinc`, shared by both; horde binds building status at 19.
- **Spawn rings carry a kind;** rings of different kinds at one spot in one tick become concentric
  bands (`HordeLayer.band`), and rings now count then spawn one at a time, counting only pixels open
  to their kind (before, a plain ring filled the nest's ring and the element ring lost what didn't fit).
- Debug: Spawns tab "Pixel horde" box now takes any element Swarm; `ScenarioTest.spawn_horde(count,
  offset, level, element)`.
- Tests: GUT 372 (routing, caps/colors, bands); `test_horde_element_scenarios.gd` (4): caps hold
  (biggest 29 of 2000 fire), plain + acid at one spot both spawn, 192 fire kills left at most 301
  burning pixels at once, an electric stream darkened a gun after 8 kills. Horde scenarios 16/16.
- MCP look: five kinds side by side read clearly (fire orange-red, frost blue, electric yellow, acid
  green, plain grey). Not yet seen in a real fight or at low counts (dim stacks).

## Phase E as built, part 2: diggers (2026-12-21)
- **Kind 5** (`HordeLayer.KIND_DIGGER`, `HK_DIGGER`), cap 16, violet (`DIGGER_COLOR`; the Emitter's
  glyph is a similar violet: ask the user). `routes_to_horde` takes a plain digger at its kind's size
  (3 px as an agent, one pixel in the horde, HP and bite as the agent's); element or grown diggers
  stay agents. Immune to poison, as the agents are.
- **Their own field:** `flow_cost.glsl` writes `dig_cost` (rock and buildings +0.5 a cell over open
  ground, bedrock and cliffs block), relaxed with the others while `pixel_horde` is on
  (`_dig_dist_a/b`), bound into horde.glsl at 20.
- **Moving and digging** (`propose_digger`): the best of the 8 neighbors by the dig field, where a
  rock face, wall or building straight ahead (not diagonal) counts like open ground; when the best
  is one of those the stack stays and digs (`dig_into`): stone and ore wear by `DIG_DPS` 1.0 per
  digger per acting tick (~0.6 HP/s each; `wear_rock_by(..., loud = false)`: enemy digging makes no
  noise), walls break by chance (`WALL_DIG_HP` 6), buildings take the kind's bite per digger.
  Broken rock leaves rubble piles, which the horde walks over, so the tunnel becomes a lane.
- Tests: `test_horde_digger_scenarios.gd` (3): 160 diggers broke 34 of a 49×8 stone bar's pixels
  and all reached the core while 600 plain walked round it untouched; 12 diggers broke 5 stone in
  8 s, 120 broke 29. Full scenario run 64/64.
- **Not seen by eye** yet; not tried in the cave world (do they tunnel from a burrow toward the base?
  does the tunnel draw the plain swarm after them?).

## Phase E as built, part 3: flyers (2026-12-21)
- **Kind 6** (`HordeLayer.KIND_FLYER`, `HK_FLYER`, `hflyer(cell)`), cap 64, rose pink (`FLYER_COLOR`; pale teal until 2026-12-21).
  `routes_to_horde` takes a plain flyer at its kind's size (2 px as an agent, one pixel in the horde);
  element flyers stay agents.
- **Same cells, not an air layer of their own** (deviation from the plan line above): a second cell
  buffer would have doubled every hitter (bullets, beam, pulse, cone) and the damage/status code.
  Flyers share the ground stacks' cells, but `open_for(c, group)` lets them into wall and building
  pixels (`air_open`: anything but stone, ore, bedrock and the core), over water without wading and
  across cliffs. Cost: a flyer stack and a ground stack can't share a pixel, so a flock crossing a
  dense ground stream has to weave through it.
- **Moving** (`propose_flyer`): the flyers' field `fly_dist` (binding 21, the agents' existing field:
  open everywhere but rock), acting on `FLY_MOVE_CHANCE` 0.4 of ticks (about 20 px/s at the front:
  60 px in ~3.2 s; agent flyers fly 32 px/s, walking stacks ~7), half the stack per move, a wide buzz
  (`FLY_BUZZ` 1.4 flow px) and a pull toward fuller neighbors (`FLY_FLOCK` 1.2 × √fullness). They never
  bite. The first try acted every tick: ~50 px/s, a single Riveter downed 4 of 300.
- **Damage:** of the ground, only a blast reaches them (no water, fire, poison), as for agent flyers;
  statuses given by hits still apply. Kills drop rubble as usual (spilling off wall pixels).
- **Seen and hit:** fog bit 1 (the air) for render, hover (`probe.glsl`) and turrets
  (`horde_can_hit`); sight checks at `FLYER_HEIGHT`; drawn with `TAG_FLYER` and a wing flicker. A
  flyer stack needs the turret's whitelist flyer bit, so the Sprayer can't reach them; ground stacks
  still ignore whitelists (the Drill's lacks Swarm but hits stacks since phase B). The bins' front
  is measured on each stack's own field.
- Tests: GUT 372 (routing, cap); `test_horde_flyer_scenarios.gd` (3): 300 flyers crossed a closed wall
  ring (first at the core after 3.2 s, 100 after 6.3 s) where 600 walkers got none through; a stone
  ring held all 300; Riveter 11 killed, Sprayer 0. Full scenario run 67/67.
- MCP look (cave hollow, no obstacles): flyers come out teal and stream to the core as a thin line
  like the walkers; **the teal is close to the core's cyan**; clumping isn't visible in the open
  (biggest stack 9 of 64 in the wall test).

## Layers as built (2026-12-21; DESIGN.md "Horde layers")
- **Layout:** cells, damage, intent, accepted and statuses hold `HordeLayer.LAYERS` (3) map-sized slices:
  ground 0, air 1, underground 2 (`HL_*` in horde_common.glslinc). Slot = layer × w × h + pixel
  (`cidx`/`cidx_in` in horde.glsl, `horde_index(q, layer)` in horde_hit.glslinc). Bins: one set per
  layer from `horde_bins_base`. At 1024² that is ~72 MB of buffers (cells 12, damage 12, intent 12,
  accepted 12, status 24). **Cost:** the four sim passes now run over all three layers whenever any
  stack is alive, so about 3x the horde's GPU time per tick even with only walkers out (not measured;
  skip empty layers by a per-layer alive count if it shows).
- **Passes:** DAMAGE, PROPOSE, ACCEPT, APPLY dispatch with z = layer (`gl_GlobalInvocationID.z` sets
  the global `L`); SPAWN takes the layer from its kind (`hspawn_layer`: flyers air, diggers underground);
  a new SURFACE pass (z = 1) lifts hidden stacks onto the ground; RENDER is one pass over all layers
  (air over ground over a hidden stack's bulge; the tremor was replaced by the bulge on 2026-12-21, `bulge_at`).
- **Air:** `open_here` = `air_open`; the flyer-only rules in ACCEPT are gone (layers can't mix). The
  damage pass ignores the ground under a flock except a blast. A Sprayer shot marks the ground slice,
  a hit on a flock marks the air slice.
- **Hitters:** `horde_can_hit(t, q, layer)` / `horde_reaches(t, layer)`: ground always, air with the
  whitelist's flyer bit, underground never. `find_horde` looks in both layers and returns the layer;
  pulse rings both; the Drill's beam hits the air too when the turret reaches it; the Sprayer cone and
  the Charge's shockwave act on the ground only; bullets hit the first stack on their path, ground
  before air at each pixel. The probe looks at air then ground; hidden diggers are never hovered.
- **Hidden diggers:** `propose_under` follows the diggers' field (`dig_dist`) through everything but
  bedrock at `UNDER_MOVE_CHANCE` 0.3; `near_target` = a standing building within `SURFACE_REACH` 9 px
  (three rings of eight samples) or `SURFACE_CORE` 24 px of the core along the field; `surface_room`
  refuses buildings, walls, the core and bedrock, and breaks stone/ore with `wear_rock_by(.., false)`
  (quiet). Underground stacks take no damage and get no statuses. Tremor: `TREMOR_CHANCE` 0.06 a frame.
- **Tests:** GUT `test_kinds_spawn_in_their_layer`; `test_horde_digger_scenarios.gd` rewritten (5):
  diggers pass under a stone bar (160 hidden at 2 s, 0 up, bar untouched, 22 at the core), no kills
  while hidden (Riveter: 0 in 3 s, kills once up), a stone ring round the core gets broken from inside
  (812 → 790), plain walkers still go round, 120 diggers dig more than 12 (26 vs 11 stone in 12 s,
  a narrow margin: the 2x assert passed once). `test_flyers_pass_over_a_packed_ground_stream`: 3000
  walkers jammed at a wall ring, 300 flyers over them: 100 at the core after 6.3 s, as fast as with no
  crowd. Full run 70/70.
- **MCP look:** core in the picked color; the flock reads teal over the hollow. Spawning 600 next to the
  core killed it again before a look at the tremor.

## Risks
- GPU cost at 1024²: the prototype ran 0.47 ms a tick at 512². Expect about 2 ms at 1024² before
  tiles are skipped. If it runs over, skip 32 px tiles with no stacks (an active-tile list built
  in Apply).
- The flow field is 4 px per cell, so a 2-3 px tunnel may route badly per pixel. Fall back to
  stepping toward any lower neighbor, as the prototype's per-pixel field did, if lanes jam.
- Scenario tests and the bot assume the swarm is made of agents. Phase D moves them, and phases
  A-C leave them alone.
