# Pixel Tower Defense — UI/UX implementation brief

**Decision baseline:** 2026-12-15 · Godot desktop game · Player-facing UI redesign

## 1. Instructions for Claude

Implement a world-first, floating, purely functional UI for the existing Pixel Tower Defense project. This document consolidates the player's confirmed preferences from a design interview. Read it alongside the current `DESIGN.md`, source code and the two supplied visual references:

- `pixel_tower_defense_hud_reference.png` — persistent HUD components.
- `pixel_tower_defense_ui_reference_sheet_2.png` — contextual and management components.

**Source precedence:** current game code and latest gameplay decisions govern mechanics, values and existing behavior; this README governs the desired UI/UX; reference images govern visual treatment and component appearance. Where they disagree, do not blindly reproduce the image. Inspect the actual repository before implementing, identify conflicts, and ask before consequential changes to gameplay or architecture. Earlier entries in DESIGN.md may have been superseded by later dated decisions.

The reference sheets are component sheets, not literal screen layouts. In particular, do not reproduce the continuous top bar shown in Sheet 1, the finite wave count, arbitrary speed options, placeholder sprites, example resources, example costs, or per-building upgrade buttons shown in either sheet. Runs are endless, essence is uncapped, and upgrades are global run-wide tracks. Preserve existing controls and actual catalog data. Do not redraw or restyle the game world.

### Player experience

The player normally watches a frontline of roughly 150–200 turrets fighting swarms, occasionally checking the backline for flying enemies. Typical interventions are relocating depleted extractors, supplementing rear defenses, extending the frontline, and purchasing upgrades. Most construction happens in real time, with occasional tactical pauses. Experienced players should be able to use hotkeys, pipette existing buildings, drag to build many, and duplicate preferred arrangements using blueprints. The UI should support that loop rather than make base administration the primary experience.

### Non-goals

- No permanent command-center sidebars or large panels framing the battlefield.
- No futuristic HUD, holograms, military stencil typography, decorative metal frames, rivets, hazard stripes, artificial wear, or themed ornamentation.
- No mandatory combat/build/economy modes; contextual tools and windows augment normal play.
- No gameplay rebalance, new currencies, new building types, new research mechanics or changes to simulation rules as part of the UI pass.
- No replacement of the existing GPU world rendering, lighting, procedural sprites, bot or simulation architecture merely to implement UI.

## 2. Confirmed HUD composition

Independent floating modules with gaps between them; the world occupies the vast majority of the viewport. The diagram is a placement guide, not a pixel-perfect layout.

```text
┌──────────────────────────────────────────────────────────────────────────┐
│ [Core / pinned resources]    [‹ past | CURRENT | future ›]    [Time]     │
│ [!] [Idle] [Full] ...                                                    │
│                                                                          │
│                                                                          │
│                         UNOBSTRUCTED BATTLEFIELD                         │
│                                                                          │
│                                               [Inspector / drawer ONLY  │
│                                                when opened or selected] │
│ [Minimap]                 [Quickbar row 2 ...]       [Build][Prints][Upg]│
│ [Layers]                  [Quickbar row 1 ...]       [Stats][Res.][View]│
└──────────────────────────────────────────────────────────────────────────┘
```

| Anchor | Component | Behavior |
|---|---|---|
| Upper left | Core integrity and pinned resources | Compact numerical counters and capacity gauges; expandable resource inventory. |
| Upper left, below resources | Alerts | Icons only in default state; hover for detail; click for relevant action. |
| Upper center | Wave carousel | Horizontal history/current/forecast cards with enemy thumbnails. |
| Upper right | Time controls | Pause/play, speed, current wave state; use existing supported controls. |
| Lower left | Minimap | Navigation and optional map layers; no hidden enemy information. |
| Lower center | Quickbar | Configurable slots, optional multiple rows, buildings/tools/blueprints. |
| Lower right | Hybrid management grid | Rectangular button cluster with contextual live indicators. |
| Above lower-right grid | Selection inspector and drawers | Visible only when relevant or explicitly opened. |
| Cursor / world | Tooltips, ghosts, selection outlines, warnings | Spatial feedback for the task at hand. |

The exact anchors for resources/minimap, 3-column × 2-row management grid, five visible wave cards, and initial toolbar row count are proposed layout defaults, not immutable requirements. Preserve the confirmed floating composition, rectangular grid and multi-row capability. Use responsive layout to prevent modules from overlapping at narrow resolutions; do not simply shrink everything until unreadable.

## 3. Persistent components

### Resources and core

The player needs to know what can be afforded and whether resources are being wasted at capacity. Quantities and storage utilization take priority over production-rate telemetry.

- Core HP is always visible and separate from ordinary resource inventory.
- Display pinned resources with icon, current amount and compact capacity gauge; full current/capacity text may appear in expanded view or tooltip. Keep quantities legible and stable as digits change.
- Pin/unpin arbitrary registered resources. Default pins should cover the existing main spending resources; exact defaults may be adjusted after playtesting.
- Overflow control opens the searchable resource drawer. No assumption that only four resources exist.
- A capped resource nearing capacity gets an amber indication; full storage is not a success state. Escalate overflow only when actual loss is occurring, if telemetry exists. Uncapped resources show quantity without a fake maximum or gauge.
- Hover shows name, exact amount, cap, net rate and existing breakdown of sources/uses/limits. Do not invent production or loss measurements.
- Aggregate storage-pressure alerts across resources. Clicking opens the relevant inventory details.
- Use actual resource IDs, names, colors, caps, spending rules and metadata from ResourceCatalog or current equivalents.

### Wave carousel

Confirmed horizontal carousel of past, current and future waves, with enemy images and cursor-relative hover detail.

- Suggested default: two past, current, two future; scroll/arrows to browse, return-to-current action, distinct completed/active/upcoming styling. Current wave remains identifiable when browsing history.
- Each card shows wave number and representative enemy thumbnails; use actual procedural sprites or catalog-generated previews, not invented monster artwork. Keep card widths stable; summarize overflow variants with a count or additional-details affordance.
- Hover an enemy: kind, count, level, size, affixes, HP and relevant known resistances/weaknesses/effects. Show only data available from the game.
- Hover a wave: origin direction(s), composition, total HP, potential core damage, estimated salvage/ore and other actual forecast fields; for history, use recorded composition and actual outcomes if available.
- Forecast must not expose hidden nest positions, dormant den contents or other fog-protected state. Past waves preserve actual composition. Future waves that depend on future storyteller/nest decisions must be labeled provisional or unknown. If only next-wave data exists, render further cards as unknown until a safe forecast interface is available; do not advance RNG or change scheduling to populate cards.
- Time countdown/progress must use actual simulation timing; no fabricated total wave count. Avoid duplicating time controls across modules.

### Quickbar

- Configurable multi-row toolbar, with optional row/page selection; players can assign, remove, reorder and reuse shortcuts.
- Support arbitrary registered building types, tools and saved blueprints, not a fixed ten-building catalog. Start with the existing vanilla shortcuts if compatible.
- Show icon, binding/slot identifier, selected state and affordability/lock state. Hover gives name, description, costs, requirements and relevant controls.
- Keep inactive slots visually quiet. Multiple rows are optional, not mandatory. Provide a way to resolve hotkey ambiguity between rows/pages.
- Pipette, direct hotkeys and copy/paste are primary paths; the catalog is for discovery and less frequent selection.

### Management grid

Confirmed hybrid rectangular grid. Suggested default:

| Build | Blueprints | Upgrades |
|---|---|---|
| Statistics | Resources | Overlays |

Each button opens its associated interface. It also supports compact live status when useful: e.g. affordable upgrades, saturated resources, pending construction or an active overlay. Normal buttons remain neutral. Indicators must not change button size or rearrange the grid. Use icon and short label, hover description and shortcut where one is actually bound. Avoid duplicating every alert as a badge.

### Minimap and time

Minimap should show known terrain, core, relevant friendly structures, visible hostiles and viewport. Support click-to-navigate and optional existing overlays. Strategic zoom and region abstraction are longer-term enhancements, not a requirement to rewrite the renderer now. Time controls reflect actual simulation pause/speed state; existing documented speeds are 0.5×, 1×, 2×, 3× unless code has changed. Preserve the existing start-paused and debug behavior.

## 4. Construction and world interaction

### Input and previews

Preserve the current input map and established interaction behavior. Proposed new bindings below must be checked for conflicts before implementation (notably B currently toggles the bot, R restarts, U opens upgrades, T cycles extractor mode, and existing number keys select construction tools). Keep debug bindings functional and separate from player controls; resolve collisions with the user rather than silently remapping them.

| Interaction | Desired behavior |
|---|---|
| Hotkey | Select assigned building/tool directly. |
| Pipette (proposed Q) | Pick the hovered building type for placement without opening the catalog; respect unlocks. |
| Left drag with build tool | Bulk placement with existing spacing/fill behavior. |
| Shift-drag | Existing box selection behavior. |
| Relocate | Move existing building(s), especially extractors, through existing move rules. |
| Ctrl+C / Ctrl+V | Copy selected arrangement and activate a paste preview; desired future blueprint workflow. |
| Rotate / mirror | Blueprint transformations, bindings to be decided without conflicting with restart. |
| Escape / cancel | Cancel the active tool or close the focused window; preserve existing right-click/drag semantics. |

- Show ghosts, footprint, effective firing/collection coverage, actual link preview, and valid/invalid placement feedback. Respect real placement rules, including fog placement changes and walls' sight requirement. Do not implement a fictional fixed build area.
- Reuse existing solid/dashed/red link semantics for built relays, blueprint relays and missing connections.
- Cursor tooltip shows type, count, total placement costs by resource, available amount/shortfall, and relevant invalidity reasons. Calculate actual costs for each proposed placement (including generator scaling or mod-specific pricing). Distinguish placement cost from build power delivered later; do not charge build power as an invented purchase currency.
- Partial affordability must be clearly indicated; preserve existing commit policy unless user approves a change. Preview and commit should agree under the same state, with revalidation on commit in real time.
- Relocation preserves applicable settings and existing XP/identity rules; show cost only if applicable. Group relocation preserving relative spacing is a proposed enhancement, not assumed implemented.
- Avoid large tooltips that obscure the target. Clamp tooltip placement to viewport and flip when necessary.

### Blueprints

Desired system supports repeatable frontline batteries, extraction outposts and backline/anti-air defenses. Provide temporary copy/paste and a searchable reusable blueprint library, including quickbar assignment. Preserve relative positions, building IDs and applicable configuration (extractor mode, targeting, relay service discipline); support rotation/mirroring when implemented. Do not clone earned XP, HP damage state, ammunition or stored resources. Aggregate arbitrary resource costs and handle unavailable mod content/locked buildings explicitly. Use existing placement validation and game actions. If blueprint systems do not yet exist, treat them as separate feature milestones; do not silently introduce a new simulation implementation in a UI refactor.

## 5. Hybrid building inspection

Confirmed: hover for lightweight information at the cursor; click for a persistent, actionable inspector above the management grid; deselect to hide it. Healthy buildings do not show permanent status bars.

- Hover: identity, relevant quick stats and current operational status. No interactive controls in hover-only tooltips.
- Selected: identity/icon, health, status, applicable stats and commands. Show only capabilities the building actually supports. Keep panel location predictable when selection changes.
- Turrets: ammo, XP/level, damage or blast size, fire rate, range and supported targeting. XP is earned; combat upgrades are global, not purchased turret levels.
- Extractors: gather/cut marked/clear all, reach, applicable storage/output and relocate. Distinguish no eligible material from disconnected, storage full or disabled.
- Relays/core: connections, link load, service discipline and repair/ammo/construction queues where available. Overdrive is core-level, not an independent generator upgrade.
- Generators: real output and operational state. Other buildings expose only actual capabilities.
- Multi-selection: grouped counts by building type, aggregate relevant stats/status counts, commands valid for selection. Clicking a type may narrow the selection (proposed). Clearly represent mixed settings and which subset a command affects. Copy, relocate, sell and blueprint actions should use existing rules; destructive bulk actions should have appropriate safeguards.
- Do not create one bespoke scene per building type; compose reusable inspector sections from supported capabilities.

## 6. Exception indicators and tactical alerts

Confirmed exception-based world indicators, icon-only top-left alerts and tactical notifications. Healthy buildings remain visually clean. Use screen-space-readable indicators independent of world lighting, with icon shapes as well as color. At zoomed-out views, aggregate or suppress overlapping indicators rather than filling the screen. Preserve world-space building identification and current render effects.

| Condition | Proposed presentation |
|---|---|
| Idle extractor | Passive icon on affected structure; aggregate top-left alert. |
| Ammo depleted / sustained supply shortage | Amber exception icon; detailed reason on hover. |
| Disconnected / disabled | Distinct exception icon; distinguish EMP from network failure. |
| Pending construction | Existing ghost/progress cues; avoid warning spam for normal queues. |
| Building damaged | Contextual indicator where appropriate; routine frontline damage does not trigger global notifications. |
| New backline threat / core damage | Highlighted alert, brief notification, sound and directional indicator if off-screen. |
| Den awakened / incoming boss | Tactical warning if actual event is available and player is entitled to know. |
| Storage saturated / affordable upgrade | Passive aggregated alert or management button state; no repeated toast/sound. |

Hover an alert for details; click opens a compact list of affected buildings/resources/events, with locate actions for spatial targets. Off-screen critical threat arrows point toward the event and are clickable to navigate. Never automatically move camera or pause. Do not reveal hidden enemies through alerts. Deduplicate, coalesce by category/location, and rate-limit repeated events. Clear resolved alerts. Severity thresholds, cooldowns, sounds and per-alert preferences are implementation defaults to tune; avoid screen flashes by default. Use existing signals/events where available.

## 7. Adaptive hybrid management windows

Confirmed adaptive hybrid: frequent interactions use drawers, deeper browsing uses centered windows, transient information uses contextual popups. Gameplay continues unless explicitly paused. Preserve selection and camera unless a deliberate navigation action changes them. Suggested assignments:

| Interface | Presentation |
|---|---|
| Instant upgrades | Upward expanding drawer |
| Resource inventory | Expanding drawer, optionally pinnable |
| Building catalog | Centered searchable window |
| Blueprint library | Centered searchable window |
| Production/combat statistics | Centered window |
| Overlay selector | Compact menu |
| Settings | Centered window |
| Selected building/group | Contextual dock |
| Hover/placement/alert details | Cursor tooltip or compact popup |

Drawers should not obscure the quickbar or management grid. Centered windows have obvious close controls, search focus and scrolling. UI interaction must not accidentally place buildings or issue world commands underneath it. Resolve overlapping drawers/inspector through a predictable stacking policy; free-drag window positioning is not a confirmed requirement. Debug workbench remains separate, accessible via its current binding, and retains all controls.

### Continuous upgrades

Confirmed instant purchases of existing global run-wide upgrade tracks, not a technology tree or physical research system. Organize by catalog-defined categories (economy, logistics, storage, combat/unlocks and others as supported). Show current level/cap, current effective value → next value, actual cost by resource, and purchase availability. Distinguish insufficient funds, storage-cap gating, prerequisites and max level. Support search/filter, affordable-only view and optionally favorites. Purchase invokes existing action; update balances and stats immediately after success. Do not fabricate uniform scaling formulas or change currencies. Keep global upgrades distinct from turret XP.

### Resource inventory and statistics

Inventory is a scalable, grouped/searchable list or grid with icon, name, amount, cap/gauge and rates where available. Pin controls update HUD. Support uncapped and unknown-capacity cases. Statistics should expose actual measured resource sources/uses, overflow, network bottlenecks and combat history as available; historical charts are an enhancement if the game lacks history collection. Never present synthetic telemetry as real.

### Building catalog

Search by name/category/tags and optionally mod source. Dynamic categories, scrollable icon grid, favorites, detailed cost/requirements tooltip or detail pane. Locked/disabled entries explain why. Selecting activates placement; assigning a shortcut should be a separate clear action. No hard-coded category count or fixed building list. Separate non-building tools where appropriate.

## 8. Visual language — pure functional

Use reference sheets as component styling guides: warm charcoal panels, thin neutral borders, lightly rounded or square corners, restrained amber selection, readable sans-serif type, compact spacing and simple silhouettes. The pixel-art world supplies the personality. Prefer existing building/enemy/resource icon imagery or procedural previews. No gratuitous textures, gradients, glow or framing. UI should be consistent in daylight, darkness and under postprocessing.

Proposed initial theme tokens (adjust after visual testing):

| Token | Hex |
|---|---|
| Background | #252522 |
| Panel | #302F2B |
| Control | #3B3A35 |
| Border | #595851 |
| Primary text | #DDDCD4 |
| Secondary text | #A5A39A |
| Selection | #C3A16C |
| Positive | #92AC81 |
| Warning | #D0AA64 |
| Danger | #CC7865 |
| Disabled | #74736C |
| Recessed | #1C1D1B |

Use color semantically, not as decoration. Full capped resources must not appear green merely because their gauge is full; low stock is not inherently critical unless it blocks a relevant action. Preserve existing resource identity colors where useful. Distinguish hover, pressed, selected, focused, disabled and unavailable states; ensure legibility and keyboard navigation. Suggested desktop baseline: 1920×1080, test current 1152×648 viewport, configurable UI scale independent of camera zoom, 4 px spacing grid, ~14–16 px main text and ~12–13 px secondary at reference resolution. These are starting points, not mandatory pixel dimensions. Avoid baked text in textures.

## 9. Godot engineering and mod extensibility

Inspect existing HUD, input actions, resource/building/upgrade/enemy catalogs, directors, gameplay command paths, and debug panel before making changes. Reuse what exists. Keep existing post-FX/world/HUD separation (DESIGN.md describes world postprocessing below HUD and debug above it). UI should remain unaffected by scene grading and lighting.

Suggested logical components, not a mandated scene tree or file naming scheme:

```text
HUD / CanvasLayer
  FloatingLayoutRoot (Control)
    CoreAndPinnedResources
    AlertStrip
    WaveCarousel
    TimeControls
    TacticalMinimap
    Quickbar
    ManagementGrid
    SelectionInspector
  WindowLayer (drawers and centered windows)
  NotificationLayer (toasts and offscreen indicators)
  TooltipLayer
```

- Centralize styling in a shared Godot Theme and reusable StyleBox resources; use containers, anchors and minimum sizes rather than absolute coordinates copied from images. Decorative textures are unnecessary.
- Keep UI state separate from simulation state. Read authoritative model/catalog values; send commands through existing validation and action interfaces, never mutate gameplay state directly from visual controls.
- Design for stable namespaced content IDs, localized display names, icons/fallbacks, categories, sort order, descriptions, costs and capability metadata. Extend current definitions only where needed and with approval for consequential architecture changes.
- Catalogs, resource lists, upgrade rows, quickbar assignments and inspector sections are data-driven. Arbitrary resource costs are collections, not fixed rubble/ore fields. Modded content uses the same UI pathways as vanilla. Unsupported custom capabilities degrade gracefully; a custom inspector extension API is a future design choice, not a requirement to execute arbitrary mod UI code now.
- Persist user preferences (pins, quickbar pages/rows, UI scale, overlays and relevant settings) separately from run state; handle missing content IDs without crashes. Do not persist game-run upgrades globally.
- Performance matters: avoid a Control node per world building/enemy; batch or pool visible exception markers, cull offscreen elements, aggregate at scale. Avoid scanning entire world/catalog every frame, synchronous GPU readbacks for UI, and rebuilding whole trees on every tick. Use signals, existing snapshots, cached previews and throttled updates where appropriate. Profile before/after with bot runs and large selections.
- Suggested UI stress cases (not gameplay limits): 100 resource types, 500 building definitions, 30 categories, 200 upgrade tracks, large multi-selections. Test with synthetic catalog data only in isolated UI tests; do not add fake items to the live game.

## 10. Delivery sequence and acceptance checks

Start by reporting the existing UI structure, available telemetry and action interfaces, keybinding conflicts, and which features are already implemented vs missing. Propose a small migration plan; do not undertake a wholesale rewrite of gameplay systems. Implement incrementally and keep each phase playable.

1. Shared theme and reusable primitives; floating HUD anchors, resource strip, time controls and existing functionality parity.
2. Quickbar and management grid, scalable catalog/resource drawer, input focus and affordability feedback.
3. Hybrid inspector and multi-selection; bulk placement and relocation feedback using existing actions.
4. Wave carousel, continuous upgrades drawer, tactical alerts and exception markers using available data.
5. Blueprint/pipette integration, historical telemetry, advanced minimap/overlays and mod-facing extensions as supported; separately scope missing gameplay capabilities before implementing them.

Acceptance checklist:

- [ ] At normal play, battlefield dominates; no permanent large sidebar or continuous screen-wide frame.
- [ ] Floating modules match agreed anchors; 3×2 management grid and optional second quickbar row do not overlap at 1152×648 or 1920×1080.
- [ ] Wave carousel shows actual past/current/known future data; hovering enemies provides contextual detail; unknown future data is clearly indicated.
- [ ] Resource gauges and availability remain accurate across spend, overflow, uncapped resources and arbitrary multi-resource costs.
- [ ] Hotkeys, drag construction, box selection, mark/unmark, extractor relocation and debug controls remain functional; UI clicks do not leak into world actions.
- [ ] Healthy buildings have no permanent added status clutter; idle extractors and relevant failures are discoverable; off-screen critical threats can be located without forced camera jumps.
- [ ] Hover inspection is lightweight; selected inspector disappears on deselect; mixed groups show valid commands and meaningful aggregate data.
- [ ] Global upgrade purchases use actual rules, prices, caps and currencies; no unintended per-building upgrades.
- [ ] Catalogs and resource UI accept additional definitions without layout/code changes per item; missing icons/IDs handled gracefully.
- [ ] Drawers/windows preserve gameplay pause state, selection and camera, except deliberate actions; keyboard focus and Escape behavior are predictable.
- [ ] UI stays readable at night and under glow/fog; world rendering and simulation are unchanged.
- [ ] Test with an actual active frontline and bot run; measure UI overhead and confirm no meaningful simulation regressions. Document remaining limitations, decisions and any gameplay dependencies not implemented.

## 11. Decision boundary

**Confirmed by the player:** pure functional visual style; floating modules; icon-only top-left alerts with hover details; horizontal visual wave history/forecast carousel with cursor tooltips; bottom-center multi-row toolbar capability; rectangular hybrid bottom-right management grid; hybrid building inspection; exception-only building status; tactical notifications; adaptive hybrid windows; continuous upgrades; resource affordability and storage utilization; hotkeys, bulk building, extractor relocation, desired pipette and blueprint/copy-paste workflows; scalable resources/building catalogs for modding.

**Proposed defaults to validate:** exact sizes/colors/fonts, resource pins, minimap placement, initial wave-card count, exact management grid membership/order, tooltip delays, alert thresholds and sound policies, drawer stacking, shortcut assignments, multi-selection details, stress-test sizes and implementation sequence. Named fronts, strategic aggregation, advanced statistics, blueprint persistence and mod extension APIs may require additional game-side support. They are not authorization for speculative redesigns.

The intent is a fast, unobtrusive interface that makes the existing simulation easier to play and understand. Use the two visual sheets for styling and this brief for behavior; prioritize verified mechanics over anything depicted in an example image.
