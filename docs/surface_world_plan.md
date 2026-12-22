# Surface world with biomes, floor and air decoration

## Context
The user wants to leave the underground cave world (1024², sealed pockets, CaveLayout) for a "normal" surface world. Standard terrain generation brings height back as a main feature: hills, cliffs, canyons, water. Biomes change as you go farther from the core. The floor gets lots of detail, the air layer gets decoration too, and hidden things are telegraphed with cracks, stains and faint glows. For now the hints stay visible; later the unexplored shroud will gate them.

Decisions taken with the user (2026-12-21), recorded in DESIGN.md as the first step:
- **Enemy homes:** nests and dens sit on open ground at a distance and are found by exploring. Nests stream from the start; dens sleep until noise or the player gets close. Digging stays for mining and making chokepoints, not for opening nests. The rules for sealed burrows only apply on the cave map.
- **Biome layout:** organic regions with noise-warped borders. Which biomes can appear depends on distance: gentle near the core, harsher farther out.
- **Biomes, first set:** Meadow (start), Forest, Badlands, Tundra, Volcanic.
- **Floor detail:** mostly looks, in its own layer. A few become real materials: tall grass/dry brush burn, mud slows, ice slides, lava burns, tree trunks are solid and burnable.
- **Rock:** mostly open land, cut by ridges, massifs and outcrops that form chokepoints and hold ore. The amount varies by biome.
- **Air decoration:** tree canopies, overhangs and mist that turn see-through over enemies, buildings and the cursor, plus ambient touches (drifting leaves, cloud shadows).
- **Cave world:** stays selectable as a Map tab layout. The surface becomes main.tscn's default.
- The sun and day/night fit again, so no lighting change is needed.

## What exists to reuse
- `prototype/perf/shaders/world_generate.glsl`: the surface generator is still there (`height_at`: hills, terraces/cliffs, canyons, core plateau; materials from height, slope and noise; ore veins; `hardness_at`). The cave path is behind `p.cave_count > 0`.
- `game/data/terrain_settings.gd` / `slice_terrain.tres`: the surface knobs. `game/cave_layout.gd`: the model for a CPU plan from the seed, uploaded as a buffer (`to_bytes`), with `claim_pocket` for nests and dens.
- `GpuWorld._place_in_pockets` (gpu_world.gd ~1134) places structures from a CPU plan; the non-cave GPU path (`nest_place` in agents.glsl) places them by angle.
- Palette `PAL_*` in `common.glslinc`; `world_render.glsl` colors cells (`mottle`); `light.glsl` lights them; `world_step.glsl` runs the material rules (grass burning at ~170).
- Bot: `bot_player.gd` has a non-cave mode (`caves = false`) that walks to nests instead of digging.
- `MapFile` saves the cells and heights. New images must be added to it.
- Cell bits: 0-7 material, 8-15 life, 16-23 shade, 24 mark, 25-26 hardness. Only 27-31 are free, so **biome and decoration get their own images**.

## Plan (phases; each one ends playable, with tests and an MCP look)

### Phase 1: Surface world + biome regions (looks and terrain shape)
- **`game/data/biome_catalog.gd` BiomeCatalog:** ids 0-4 (Meadow, Forest, Badlands, Tundra, Volcanic) with name, palette (ground, ground alt, rock, accent), rock amount, hardness weights (soft/stone/hard), height params (hill scale/height, cliff, canyon, water), min/max distance band and weight. Mirrored as consts in a new `shaders/biome.glslinc`, the same pattern as EnemyCatalog / agents.glsl.
- **`game/surface_layout.gd` SurfaceLayout** (sibling of CaveLayout, unit tested):
  - From the seed: region seeds (jittered points, ~60-120 px apart) with a biome picked by distance from the core (Meadow guaranteed round the core).
  - Nest and den sites on flat, dry open ground, tiered by distance, spaced apart, ≥50° apart for the first nests.
  - `to_bytes()` for the GPU; `claim_site(slot, angle, is_nest)` mirrors `claim_pocket`.
- **Generator:**
  - `world_generate.glsl` gets a surface path. It finds the two nearest region seeds (warped by fbm for organic borders) to get a soft biome weight, blends the biomes' height params, then picks materials with the biome's rock amount, ridges/massifs (a ridged-noise band for chokepoints), ore in rock, water in basins and hardness tiers.
  - Each nest/den site gets a small flattened clearing.
  - Writes a new **biome image** (`r8ui`: biome id, plus the blend toward the neighbor in the high bits) that render and sim read.
- **TerrainSettings:** add `surface_biomes: bool` (or a layout enum) + region size; new preset `data/surface_terrain.tres`, set in main.tscn. The cave map moves to a Map tab layout (`map_tools.gd` LAYOUTS gains "Surface").
- **Render:** `world_render.glsl` takes ground, rock and grass colors from the pixel's biome palette, blended across borders; `light.glsl` unchanged.
- **Placement:** `GpuWorld` uses `SurfaceLayout.claim_site` in the surface world (`_place_in_pockets` generalized to any site plan). NestDirector and DenDirector run with "never sealed". Dens wake by noise/approach as now.
- **Main/bot:** `main.gd` ~272 picks cave vs surface; the bot runs its non-cave mode on the surface.
- **MapFile:** save and load the biome image (old files without it load as all Meadow).

### Phase 2: Floor decoration layer (looks only, lots of it)
- New **deco image** (`rg8`: kind + variant), written by the generator from per-biome deco tables:
  - Meadow: flowers, tufts, pebbles, clover.
  - Forest: leaf litter, roots, mushrooms, ferns.
  - Badlands: cracked earth, sand ripples, bleached bones.
  - Tundra: frost crust, snow drifts.
  - Volcanic: ash, cinders, glowing cracks.
- `world_render.glsl` draws it on floor cells only (empty/grass ground), so piles, walls, buildings and enemies cover it naturally.
- Fire, blasts and digging clear deco under them (a write in `world_step.glsl` / the blast code). Scorch marks become a deco kind left by fire.
- The rule: deco stays low-contrast and desaturated, so the horde and buildings keep the strong colors (DESIGN.md palette rule).

### Phase 3: The few real materials
- New `M_*` materials, each with a color, rules in `world_step.glsl`, movement effects in `agents.glsl` / `horde.glsl`, and a tooltip name:
  - `M_WOOD` (tree trunks: solid, block, burn into fire then ash/rubble)
  - `M_BRUSH` (dry brush/tall grass: burns fast)
  - `M_MUD` (slows)
  - `M_ICE` (slides/slows; fire melts it to water)
  - `M_SNOW` (slight slow; melts)
  - `M_LAVA` (burns what crosses it, glows via the light map tag)
- Generated by biome. Each rule is checked in a scenario test (behavior, not exact numbers).

### Phase 4: Air layer decoration
- At generation, trees in forest (sparser in meadow/tundra) write a **canopy mask** (a channel in the deco image, or its own `r8` image: canopy coverage + tree hash).
- A render step after enemies and buildings draws the canopy and mist with alpha. It turns see-through within a few px of agents, horde stacks, buildings, the cursor and selection (read from the existing occupancy/vis textures and the horde bins). Burnt or felled trunks remove their canopy.
- Ambient: cloud shadows (moving noise in `light.glsl`), drifting leaves/ash/snow as cheap screen particles by biome.

### Phase 5: Telegraphing hidden things
- Deco "hint" kinds stamped around hidden things: cracked ground + a faint pulsing glow round a sleeping den; stains/damp patches over the future hazard pockets (roster step 5: gas, oil, water) once they exist.
- Always visible for now. A later switch gates them behind the unexplored shroud (`hide_unexplored`).

## Critical files
`prototype/perf/shaders/world_generate.glsl`, `world_render.glsl`, `world_step.glsl`, `light.glsl`, `common.glslinc`, new `biome.glslinc`; `prototype/perf/gpu_world.gd` (new images, uniform sets, site plan); `game/surface_layout.gd` (new), `game/data/biome_catalog.gd` (new), `game/data/terrain_settings.gd`, `game/data/surface_terrain.tres` (new), `game/main.tscn`, `game/main.gd`, `game/ui/map_tools.gd`, `game/tools/map_file.gd`, `game/nest_director.gd`, `game/den_director.gd`, `game/bot/bot_player.gd`; DESIGN.md, NEXT.md, CLAUDE.md code map.

## Verification
- Load the `godot-practices` skill before code; check `editor_get_console` after each batch of edits.
- GUT: `test/unit/test_surface_layout.gd`. Same seed gives the same plan. Meadow round the core. Biome tier rises with distance. Sites are on flat dry ground, spaced apart, with the first nests ≥50° apart. Then run the full suite headless.
- Scenarios: the full run stays green (blank arenas are unaffected). Add a `test_surface_scenarios.gd`: every nest site has a path to the core on a few seeds; then the phase 3 material rules (mud slows, brush burns, lava burns, ice melts).
- MCP playtest (budget: ≤5 low screenshots, ~20 calls): new surface map, screenshots of the core area (day), a biome border, a far biome at night; check that nests stream and a den wakes; one bot run to wave ~8. After phases 2 and 4: check the horde stays readable over deco and under canopies.
- End of each phase: update NEXT.md and DESIGN.md, and say it's a good point to /clear.
