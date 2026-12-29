# MilestoneCatalog

`game/data/milestone_catalog.gd` · extends `RefCounted`

The milestone ladder (DESIGN.md "Milestone ladder" and "Progression: the first slice"): steps of lifetime worth, each with a fixed reward. The bigger early ones make a turret free from the start of every run (TURRETS); every other one gives tech points. What a player has is always worked out from their lifetime worth (turrets_at, points_at) and never saved by itself, so a reward can't be lost or given twice, and changing the ladder reaches old saves too.

## Constants

- `STEPS: PackedFloat64Array = [1.0, 1.2, 1.5, 2.0, 2.5, 3.0, 4.0, 5.0, 6.0, 8.0]`: The steps in every decade from FIRST_DECADE (10^3) up to 100M: about ×1.25 apart, so they come at a steady pace while kills grow exponentially.
- `BLOCK: float = 1e8`: From 100M on there is one every BLOCK, up to BLOCKS of them (a billion).
- `TURRETS: Dictionary[int, int]`: The turret (a BuildingCatalog kind) a milestone makes free for good, by its worth (Claude's first pass, to tune).
- `POINTS_SHARE: float = 0.05`: A milestone without a turret gives this share of its worth in tech points (kills earn points by worth too, #55; this is a bonus on top; first pass, to tune).

Also: `RARITY_NAMES: PackedStringArray`, `RARITY_COLORS: Array[Color]`, `FIRST_DECADE: int = 3`, `LAST_DECADE: int = 7`, `BLOCKS: int = 10`

## Enums

- `Rarity { COMMON, UNCOMMON, RARE, EPIC, LEGENDARY }`

## Methods

- `static ladder() -> Array[Milestone]`: Every milestone, lowest first (shared: don't change it).
- `static next_after(worth: float) -> Milestone`: The first milestone above *worth*, or null past the last.
- `static between(before: float, after: float) -> Array[Milestone]`: The milestones reached when the lifetime worth goes from *before* to *after*.
- `static turrets_at(worth: float) -> Array[int]`: The turret kinds that are free from the start of a run at lifetime *worth*.
- `static points_at(worth: float) -> int`: The tech points all milestones up to lifetime *worth* gave.
- `static progress(worth: float) -> float`: How far *worth* is from the last milestone (0) to the next (1); 1 past the last.

## Private methods

`_build`

## class Milestone extends `RefCounted`

### Properties

- `worth: float`: The lifetime worth it is reached at.
- `rarity: Rarity`
- `turret: int = -1`: The turret kind it makes free from the start of every run, or -1.
- `points: int = 0`: Tech points it gives.

### Methods

- `_init(at: float, kind: Rarity) -> void`

## Uses

[BuildingCatalog](BuildingCatalog.md)

## Used by

[Hud](Hud.md), [LifetimeProgress](LifetimeProgress.md), [Main](Main.md), [MilestonePopup](MilestonePopup.md), [MilestoneTracker](MilestoneTracker.md), [progression_sim_runner](progression_sim_runner.md), [ProgressionSim](ProgressionSim.md), [UiContent](UiContent.md)

## Tested by

[bench_pace_scenarios](bench_pace_scenarios.md), [test_lifetime_progress](test_lifetime_progress.md), [test_milestones](test_milestones.md)
