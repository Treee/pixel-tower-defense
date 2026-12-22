---
name: godot-practices
description: Standing Godot conventions for Pixel Tower Defense and the habit of checking the standard Godot approach before building. Use before writing or changing any GDScript, scene, shader, input, UI or game-data code in this project, and when planning a new system or feature.
---

# Godot practices for Pixel Tower Defense

The user is learning Godot through this project. Default to the standard, idiomatic Godot approach, and teach it as you go.

This is a deliberately **light** rule set (agreed 2026-12-12). The game design is still open; add rules here as decisions are made, with the date.

## Before building anything
1. **Name the standard Godot way** to build the system (which nodes, signals, resources, shaders), in one or two sentences, before writing code.
2. **Check it against the rules below.** If you want to deviate, say why and get the user's OK first. Don't deviate quietly because the shortcut is faster to write.
3. **Teach while building.** When a change uses a Godot feature for the first time in this project, add a short "Godot note" in your reply: what the feature is, and why it's the standard choice here. Keep it to 2–3 sentences.
4. **Godot 4.8 is newer than some of your knowledge.** When unsure about an API or property name, check the class reference (docs.godotengine.org, "latest"), or try it and read `editor_get_console`. Don't guess.

## Rules

### 1. Static typing everywhere, zero warnings
- Type every `var`, parameter, return value and signal argument. `var thing: Node` is not specific enough when a narrower type exists.
- Use typed arrays (`Array[Tower]`).
- Treat editor warnings as errors to fix in the code you touch. Don't silence them.

### 2. Call down, signal up
- A node may call methods on its children. It never reaches up to a parent or to the main scene.
- Children announce events with typed signals (`signal killed(enemy: Enemy)`). Whoever owns them connects.
- UI connects to signals and updates itself; gameplay code doesn't push UI refreshes.
- Shared services (sound, floating text) can be autoloads.

### 3. Structure in scenes, behavior in scripts
- New entities and UI are `.tscn` scenes with meaningful node names (nothing like `@Node2D@25`).
- Settings are `@export` vars so they show in the Inspector.
- UI uses Containers and anchors, not hand-placed pixel positions.
- Art and sound are procedural (code drawing, shaders, synthesized audio). "No asset files" doesn't mean "no scenes".

### 4. Input goes through the Input Map
- All player input uses Input Map actions (`project.godot` `[input]`), read with `is_action_pressed` / `Input.get_axis`, never raw keycodes. This keeps controls rebindable and lets MCP playtests send `action` events.

### 5. Large-scale simulation runs in compute shaders (decided 2026-12-12, perf prototype)
- The pixel world, flow field and enemy agents live on the GPU: compute shaders (`.glsl` with `#[compute]`) on the main `RenderingDevice`, shown through a `Texture2DRD`. No per-entity nodes for enemies or pixels.
- All `RenderingDevice` work goes through `RenderingServer.call_on_render_thread`, with per-tick inputs passed as bound arguments.
- The sim ticks in `_physics_process` (fixed rate), never per rendered frame: at 2000 FPS, a per-frame sim made fire spread 30× too fast.
- Avoid GPU→CPU readbacks in the tick (they stall the GPU). Material ids live in `shaders/common.glslinc` and `pixel_material.gd`: keep both in sync.
- GLSL reserves words like `active`, `input`, `output`, `filter`: don't use them as names.
- For any shader, GPU buffer or GpuWorld/HordeLayer pass work, also load the `gpu-world` skill (how the passes are wired, push constants, bindings, CPU mirrors, reimporting).

## Open questions (decide with the user, then turn into rules)
- Where game state and saving live (Idle Story used one `GameState` Resource + autoload).
- Game data as typed `Resource` classes / `.tres` tables.

## Testing
- Testable game logic gets GUT unit tests in `test/unit` that don't need the main scene.
- Feel, visuals and performance get an MCP playtest (`/playtest`).
