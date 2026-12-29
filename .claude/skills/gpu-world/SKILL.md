---
name: gpu-world
description: How Pixel Tower Defense's GPU world is built and the rules for changing it: compute shaders in prototype/perf/shaders, GpuWorld and HordeLayer, push constants, bindings, structs mirrored on the CPU, readbacks, reimporting and checking shaders. Use before writing or changing any .glsl/.glslinc file, a GpuWorld or HordeLayer pass, a GPU buffer or image, or a CPU mirror of GPU data (PixelMaterial, StatusCatalog, turret record offsets).
---

# GPU world

Load `godot-practices` too: its rule 5 (sim in compute shaders on the main RenderingDevice, ticks in `_physics_process`, no readbacks in the tick) still applies. This skill is the how-to and the traps, collected from bugs already hit. Add to it when a new trap costs time, with the date.

## Map
- `prototype/perf/gpu_world.gd` **GpuWorld** owns every texture, buffer, pipeline and uniform set, and the tick:
  - `_ready` → `call_on_render_thread(_init_gpu)` makes the resources; `_exit_tree` → `_free_gpu`.
  - `_physics_process` runs fixed steps from an accumulator (at most `MAX_TICKS_PER_FRAME`); `_run_tick` (main thread) packs a **TickInput** with everything queued since the last tick (paints, marks, turret updates, ammo adds, spawns, status writes) and hands it to `_gpu_frame` on the render thread. Public methods only queue; they never touch `_rd` from the main thread.
  - `_gpu_frame`: buffer/texture updates and clears first (they can't run inside a compute list), then one compute list: generate (new map) → marks → paints → occupancy → `_dispatch_sim` (material sim, flow fields, fog) → render → horde → agents → debris → turrets → bullets → light map → light → extract/collect → masks → probe. Then the async readbacks.
  - A view-only tick (`frozen`, paused) draws without simulating: passes take a `view_only` push value and skip their sim part. Keep that true of any new pass.
  - Helpers: `_make_shader` (logs compile errors), `_make_texture`, `_image(binding, rid)`, `_buffer(binding, rid)`, `_zero_buffer`, `_make_set`, `_dispatch` (binds, pushes, dispatches, **adds a barrier after every pass**), `_push(values)`.
- `prototype/perf/horde_layer.gd` **HordeLayer**: the pixel horde's buffers and its one shader `horde.glsl`, one dispatch per mode (`MODE_*`), three layers (ground, air, under). Same patterns, own `_dispatch`/`_with_mode`.
- Shaders: one `.glsl` per pass (`#[compute]`, `#version 450`), shared code in `.glslinc`. `common.glslinc` is included by nearly everything: material ids, cell bit layout, hardness, hash/random, palette, `TAG_*` alpha tags, elevation constants.

## Adding or changing a pass
1. Write the `.glsl` with `layout(local_size_x = 8, local_size_y = 8)` for per-pixel passes (dispatch `ceili(ws / 8.0)` each way) or `local_size_x = 64/256` for per-item passes (dispatch `ceili(count / 64.0)`). Bounds-check `gl_GlobalInvocationID` against `p.size` first thing.
2. `const SHADER_X: RDShaderFile = preload(...)`, then in `_init_gpu`: `_make_shader`, `compute_pipeline_create`, `_make_set` with every binding the shader declares.
3. Dispatch it in `_gpu_frame` at the right point in the order above (what it reads must already be written this tick).
4. Free any new texture/buffer in `_free_gpu` (shaders free their own pipelines and sets).
5. Reimport and compile-check (below), check the editor console, then a scenario test for behavior or an MCP look for visuals.

A new world-sized image (like the biome image `_biome_tex` or the deco image `_deco_tex`, r8ui, 2026-12-22) touches: `_init_gpu` (make it, and `texture_clear` it if made without data), the uniform set of every pass that reads it, `_free_gpu`, and `MapFile`/`_save_map`/`load_world` (plus the `world_load` array size checked in `_run_tick`/`_gpu_frame`) if it belongs to the map.

## Push constants
- `_push([...])` writes each value as 4 bytes and pads the total to a multiple of 16. The shader's `Params` block (`layout(push_constant, std430)`) must have **exactly** that padded size: add `pad0..` fields to reach it. A size mismatch is an error at dispatch and a black or grey world.
- **The GDScript type decides the encoding:** a `float` is written as a float, an `int` as s32. A literal `0` in a slot the shader reads as `float` arrives as 0.0 by luck; `1` arrives as a tiny denormal. Pass `0.0`/`1.0` for float fields and `int(flag)` for bools. Order must match the block field by field; `ivec2 size` is two slots.
- Checked 2026-12-21: every `_push` in GpuWorld, HordeLayer and the two horde prototypes matched its shader block (order, types, padded size). Keep it that way when adding a field: count the values, and check each float slot gets a float.
- Push blocks are capped at **128 bytes** (32 values). The agents push is full; the render and light pushes are near it. When a pass needs more, move settings into a small storage buffer updated with `buffer_update` before the list, rather than squeezing.

## Bindings and uniform sets
- Binding numbers are **per shader**, not global: the turrets buffer is binding 7 in `turrets.glsl` and 16 in `agents.glsl`. When you add a binding, change the shader's `layout(set = 0, binding = N ...)` and that shader's `_make_set` list together, and check no other binding in the same shader uses N.
- Shared include files fix their own bindings: `horde_hit.glslinc` expects horde buffers at 25-29 (the `horde_hit` uniform list in `_init_gpu`); `hit.glslinc`/`rock.glslinc` expect the names declared by their includers. Read the include's header before including it somewhere new.
- Images: `r32ui` world (`uimage2D`), `rg32f` heights, `rgba8` color/lit, `r32f` flow fields. Format in the layout must match the texture's `DATA_FORMAT_*`.
- Ping-pong passes (flow relax) use two sets with the images swapped (`_set_relax_ab`/`_ba`), alternating by iteration; keep iteration counts even so the result lands in `_a`.

## GLSL traps
- **No nested includes:** Godot doesn't expand an `#include` inside an included file. A shader that includes `horde_hit.glslinc` must include `horde_common.glslinc` before it itself. Same for anything that depends on `common.glslinc`.
- Functions must be defined before use (no forward use), so include order matters: helpers that call shader-local functions go after them.
- Reserved words: `active`, `input`, `output`, `filter`, `sample`, `buffer`, `shared`, `patch` and others can't be names (`patch` cost a compile round, 2026-12-22).
- `uint` vs `int`: mixing them is an error, not a conversion. Write `0u`, `uint(x)`.
- Random dice: `hash3(x, y, frame)` → `rand01`. Use the push's `frame` (per tick, set from `_frame`), never `time`, for anything that changes the sim: tests rely on runs being nearly repeatable. `time` only drives looks.
- Races: pixels written by more than one invocation need either a Margolus-style block pass (like `world_step.glsl`, alternating offsets) or atomics (`atomicAdd`, `atomicCompSwap` as in `extract.glsl` claiming cells). Atomics make counts vary slightly between runs; tests check behavior, not exact numbers.
- An image made without data holds whatever GPU memory last held: clear it once (`texture_clear`). Phantom buildings in a second test game came from this.

## Data mirrored on the CPU (change both sides together)
| GPU | CPU |
|---|---|
| Material ids `M_*` (`common.glslinc`) | `pixel_material.gd` **PixelMaterial** |
| Cell bits: 0-7 material, 8-15 life/pile, 16-23 shade, 24 mark, 25-26 hardness (`HARD_*`, `rock_ease`), 27-29 whose blast (`blast_kind`; GPU only) | PixelMaterial, MapFile (saved maps keep the raw cells) |
| `struct Turret` (`turret_common.glslinc`, 96 bytes) | `TURRET_BYTES` and `*_OFFSET` consts in GpuWorld, `set_turret` |
| Agent record (32 bytes), status words `ST_*` | `AGENT_BYTES`, `AGENT_STATUS_WORDS`, **StatusCatalog** |
| Elements `EL_*` | **ElementCatalog** |
| Enemy kinds in `agents.glsl`, variant record (64 bytes) | **EnemyCatalog**, `VARIANT_BYTES`, `_variant_bytes` |
| Horde cell layout, `struct HordeKind` (48 bytes), `HK_*`, `HORDE_KINDS` | **HordeLayer** (`KIND_BYTES`, `KIND_*`, `kind_bytes`) |
| `TIER`, `CLIFF_STEP` | `TerrainSettings.TIER_LEVELS` |
| Dig height `DIG_TIERS_UP`, `dig_ceiling` (`turret_common.glslinc`; turrets and probe) | hover text in **WorldText** `ground` |
| Turret `Report` blocks (`turrets.glsl`: vec4 levels, charges, dark seconds) | `REPORT_BYTES`, `_on_ammo_read` in GpuWorld |
| Probe output words | **ProbeResult** (`WORDS`, `decode`) |
| Stats buffer slots (`STAT_*`) | GpuWorld `STAT_*`, `_on_stats_read` |
| `struct Biome` (`biome.glslinc`, 176 bytes: six colors, seventeen floats, three pads) | **BiomeCatalog** (`BIOME_BYTES`, `COLORS_BYTES`, `to_bytes`) |
| Deco ids `DECO_*` (`deco.glslinc`, incl. hint kinds 18-22, vents 23-24) | **DecoCatalog** (`HINTS`) |
| Mask bits `MASK_*` (`masks.glsl`) | **WorldMasks** |
| `VENT_RADIUS` (`deco.glslinc`) | `GpuWorld.VENT_RADIUS` |
| Canopy cell bits (`canopy.glsl` `make_crown`: offset to the trunk, dome, tone) | `GpuWorld.debug_canopy_share` |
| Color alpha tags `TAG_*` (incl. `TAG_CANOPY` 0.93-0.98) | thresholds in `light.glsl`, `canopy.glsl` REVEAL, `light_map.glsl` |

Structs in std430 buffers: keep every field 4 bytes (`float`/`uint`/`int`) and pad the struct to a multiple of 16 bytes with `pad` fields; a `vec3` field breaks the layout. Grow the CPU size constant in the same change.

## CPU ↔ GPU traffic
- CPU → GPU: queue on the main thread, write in `_gpu_frame` before `compute_list_begin` with `buffer_update`/`texture_update`. Per-slot fields (ammo adds, element adds) go in "add" fields the pass applies and zeroes, so a write never fights the GPU's own changes. One `buffer_update` or dispatch per item is what gets slow (~1-2 µs each: 100k placed buildings made a 460 ms frame, 2026-12-28): write records into one long array and upload neighbors together (`_record_runs`), and batch like dispatches with the items in a buffer (`PaintBatch`).
- GPU → CPU: `buffer_get_data_async(buf, callback)` after the list. The callback runs on the render thread: decode there, then `signal.emit.call_deferred(...)` to reach the main thread. Read on an interval (`MASKS_READ_TICKS`, `AMMO_READ_TICKS`, `ROCK_READ_TICKS`), only the bytes needed. For per-slot data, have the shader pack blocks that `slice().to_vector4_array()` / `to_float32_array()` copy in one go: a GDScript decode loop over 100k slots made ~190 ms spikes (2026-12-28).
- `debug_*` methods read synchronously and stall the GPU: tests and playtests only, never in play.
- Cost: measure with `time_passes` (splits the list and captures timestamps, `pass_ms`) or scenario `measure(s)`. Known: ~1.7 ms/tick at 512² with lighting, ~2.4 ms at 1024², 4-4.6 ms with ~10k horde stacks on three layers.

## Reimporting and checking a shader
The editor doesn't reimport an edited `.glsl` on its own: the game keeps running the old SPIR-V (signs: a push-constant size error, a black or grey world, a change that does nothing).
1. With the game stopped, reimport from the editor (`execute_code`, channel `editor`): find the node with `get_tree().root.find_children('*', 'EditorFileSystem', true, false)`, then `.call('reimport_files', PackedStringArray(['res://prototype/perf/shaders/x.glsl']))`. Reimport every `.glsl` that includes a changed `.glslinc`. A new file needs `.call('scan')` first. Harmless "progress dialog" errors may be logged. (`extensions_refresh` also rescans.)
2. **Compile check without starting the game:** the GUT test `test/unit/test_shaders_compile.gd` loads every `.glsl` under `res://game` and `res://prototype` and fails with the file name on any compile error (and on a shader never imported, instead of hanging). Run it alone after the reimport: `... -s addons/gut/gut_cmdln.gd "-gselect=test_shaders_compile"` (quote the argument in PowerShell). It reads what the editor compiled at import, so it only sees an edit after step 1. (`execute_code` can't call `load()`, so this can't be done over MCP.) In a running game, `_make_shader` also logs compile errors to `debugger_get_log`.
3. Never run a headless `--import` while the editor is open (breaks MCP until an editor restart), and never load an unimported `.glsl` headless (it hangs). Headless GUT is fine.

## Testing GPU behavior
- Behavior (damage, statuses, digging, horde flow) → scenario test (`test/scenarios`, see CLAUDE.md): small arena, `world.debug_materials(rect)`, `debug_rock_wear`, `debug_horde`, `followed_hp`. Check behavior or wide ratios (`assert_clearly_more`), not exact counts.
- Looks → MCP screenshot, low detail, with lighting as the player sees it; show the user before deciding.
- CPU-side packing (struct bytes, layouts like CaveLayout) → GUT unit test.
