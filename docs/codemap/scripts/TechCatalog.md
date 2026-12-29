# TechCatalog

`game/data/tech_catalog.gd` · extends `RefCounted`

The tech tree's first slice (user, 2026-12-29; DESIGN.md "Progression: the first slice"): four simple tracks bought with tech points, whose levels stay for every later run. Prices and effects come from ProgressionSettings (SETTINGS), the same numbers and formulas ProgressionSim uses, so the real pace can be compared with the model's. LifetimeProgress holds the levels.

## Constants

- `KEYS: PackedStringArray = ["damage", "economy", "worth", "start"]`: The names levels are saved under: never change one.

Also: `NAMES: PackedStringArray = ["Damage", "Economy", "Worth", "Head start"]`, `DESCRIPTIONS: PackedStringArray`, `SETTINGS: ProgressionSettings`

## Enums

- `Track { DAMAGE, ECONOMY, WORTH, START }`: Damage: all turrets hit harder. Economy: more income. Worth: kills are worth more (milestones and tech points). Start: runs begin some waves later, with the resources those would have given.

## Methods

- `static count() -> int`
- `static max_level() -> int`: Levels each track has for now: the first ring's, until ascensions open more.
- `static is_maxed(level: int) -> bool`
- `static cost(track: Track, level: int) -> int`: Tech points the next level of *track* costs at *level*.
- `static total_cost(track: Track, level: int) -> int`: Tech points all levels of *track* up to *level* cost together.
- `static scale(track: Track, level: int) -> float`: What *level* of *track* multiplies its damage, income or kill worth by (1 for Start).
- `static turret_damage(kind: int, level: int) -> float`: What Damage *level* multiplies turret *kind*'s damage scale by. A Charge's scale is its blast's radius, so it grows by the root: the area it hits grows as much as the others' damage.
- `static waves_skipped(level: int) -> int`: Waves a run skips at Start *level*.
- `static effect_text(track: Track, level: int) -> String`: The whole effect at *level* as text, e.g. "+25%".
- `static cost_in(knobs: ProgressionSettings, track: Track, level: int) -> float`: `cost()` with other knobs (the simulator's), not rounded.
- `static scale_in(knobs: ProgressionSettings, track: Track, level: int) -> float`: `scale()` with other knobs (the simulator's).

## Uses

[BuildingCatalog](BuildingCatalog.md), [ProgressionSettings](ProgressionSettings.md)

## Used by

[Buildings](Buildings.md), [LifetimeProgress](LifetimeProgress.md), [Main](Main.md), [PlayerActions](PlayerActions.md), [ProgressionSim](ProgressionSim.md), [TechRow](TechRow.md), [TechWindow](TechWindow.md)

## Tested by

[bench_pace_scenarios](bench_pace_scenarios.md), [test_lifetime_progress](test_lifetime_progress.md), [test_lifetime_scenarios](test_lifetime_scenarios.md), [test_progression_sim](test_progression_sim.md), [test_tech_tree](test_tech_tree.md)
