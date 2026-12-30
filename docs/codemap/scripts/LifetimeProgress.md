# LifetimeProgress

`game/lifetime_progress.gd` · extends `Node` · autoload `Lifetime`

What the player has earned over all runs (autoload `Lifetime`; DESIGN.md "Progression: the first slice"), saved in user://. Three things are kept apart (user, 2026-12-29):
- `kills`: the real number of enemies killed, never multiplied;
- `worth`: what those kills were worth when they fell, which milestones and the road to a billion count;
- the multipliers, each by its source (`set_multiplier()`). They aren't saved: whoever owns one sets it again on start (the Worth track's, TECH, is set here). It also keeps the tech tree's levels (TechCatalog). Tech points aren't saved: they are what the worth and the milestones gave less what the levels cost (`points()`), so spending never lowers a total, and new prices or milestones reach old saves too. Main adds a run's kills. Saving goes through a temporary file and keeps the previous save as a backup; a damaged file is set aside, not deleted.

## Signals

- `totals_changed(kills: int, worth: float)`: `kills` or `worth` changed.
- `multiplier_changed(source: StringName, value: float)`: The multiplier from *source* changed.
- `milestone_reached(milestone: MilestoneCatalog.Milestone)`: `worth` just passed *milestone* (sent once each, lowest first; loading sends none).
- `tech_changed(track: TechCatalog.Track, level: int)`: Tech *track* is at *level* now (also sent for every track after loading).

## Properties

- `kills: int = 0`: Enemies killed over all runs.
- `worth: float = 0.0`: What they were worth in all, each at the multipliers of its moment.
- `recording: bool = true`: Off, kills are ignored (automated playtests switch it off).

## Constants

- `BACKUP: String = ".bak"`: Added to the save's path: the save before the last one, and a file that couldn't be read.
- `BEFORE_RESET: String = ".before_reset"`: Added to the save's path: the progress `reset()` threw away.
- `SAVE_SECONDS: float = 10.0`: Real seconds between saves while there is something new (it also saves on exit).
- `TECH: StringName = &"tech"`: The multiplier the Worth track sets.

Also: `PATH: String = "user://lifetime.cfg"`, `DAMAGED: String = ".damaged"`

## Methods

- `add_kills(count: int) -> void`: Counts *count* enemies killed, worth 1 each times every multiplier.
- `set_multiplier(source: StringName, value: float) -> void`: Sets what *source* multiplies the worth of later kills by (1 = nothing).
- `multiplier(source: StringName) -> float`: What *source* multiplies kill worth by (1 if it was never set).
- `multipliers() -> Dictionary[StringName, float]`: A copy of every multiplier that was set, by source.
- `total_multiplier() -> float`: All multipliers together: what one kill is worth now.
- `tech_level(track: TechCatalog.Track) -> int`
- `points_earned() -> int`: Tech points earned over all runs: one per kill worth, and what milestones gave.
- `points() -> int`: Tech points to spend. (Never below 0: if prices went up, the levels stay and the rest is earned back first.)
- `can_buy_tech(track: TechCatalog.Track) -> bool`: Whether the next level of *track* can be bought now.
- `affordable_tech() -> int`: How many tracks have a level that can be bought now.
- `buy_tech(track: TechCatalog.Track) -> bool`: Buys the next level of *track* if possible and saves at once; returns whether it did.
- `load_from(path: String) -> void`: Reads the totals and tech levels from *path*, or from its backup if that file is missing or damaged; with neither they start at 0. Later saves go to *path*.
- `reset() -> bool`: Starts over: no kills, worth or tech levels. The progress so far is kept as a file next to the save (BEFORE_RESET). Returns false, changing nothing, if that copy couldn't be written.
- `save_if_changed() -> void`: Saves if anything changed since the last save.
- `save() -> void`: Writes the totals and tech levels. The new file is complete before it replaces the old one, so a crash halfway leaves one good save.

## Private methods

`_ready`, `_exit_tree`, `_apply_worth_track`, `_no_tech`, `_read`

## Uses

[MilestoneCatalog](MilestoneCatalog.md), [TechCatalog](TechCatalog.md)

## Used by

[Hud](Hud.md), [Main](Main.md), [PlayerActions](PlayerActions.md), [TechWindow](TechWindow.md)

## Tested by

[bench_pace_scenarios](bench_pace_scenarios.md), [test_lifetime_progress](test_lifetime_progress.md), [test_lifetime_scenarios](test_lifetime_scenarios.md), [test_milestones](test_milestones.md), [test_tech_tree](test_tech_tree.md)
