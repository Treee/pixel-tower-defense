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
- **E. Element kinds and tiers.** Colored horde kinds with their traits and smaller caps, tiers from
  nest upgrades. After that: nests gathering piles (DESIGN.md: picked up like the core does).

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

## Risks
- GPU cost at 1024²: the prototype ran 0.47 ms a tick at 512². Expect about 2 ms at 1024² before
  tiles are skipped. If it runs over, skip 32 px tiles with no stacks (an active-tile list built
  in Apply).
- The flow field is 4 px per cell, so a 2-3 px tunnel may route badly per pixel. Fall back to
  stepping toward any lower neighbor, as the prototype's per-pixel field did, if lanes jam.
- Scenario tests and the bot assume the swarm is made of agents. Phase D moves them, and phases
  A-C leave them alone.
