# LifetimeProgress

`game/lifetime_progress.gd` · extends `Node` · autoload `Lifetime`

What the player has earned over all runs (autoload `Lifetime`; DESIGN.md "Progression: the first slice"), saved in user://. Three things are kept apart (user, 2026-12-29):
- `kills`: the real number of enemies killed, never multiplied;
- `worth`: what those kills were worth when they fell, which milestones and the road to a billion count;
- the multipliers, each by its source (`set_multiplier()`). They aren't saved: whoever owns one (the tech tree...) sets it again on start. Main adds a run's kills. Saving goes through a temporary file and keeps the previous save as a backup; a damaged file is set aside, not deleted.

## Signals

- `totals_changed(kills: int, worth: float)`: `kills` or `worth` changed.
- `multiplier_changed(source: StringName, value: float)`: The multiplier from *source* changed.
- `milestone_reached(milestone: MilestoneCatalog.Milestone)`: `worth` just passed *milestone* (sent once each, lowest first; loading sends none).

## Properties

- `kills: int = 0`: Enemies killed over all runs.
- `worth: float = 0.0`: What they were worth in all, each at the multipliers of its moment.
- `recording: bool = true`: Off, kills are ignored (automated playtests switch it off).

## Constants

- `BACKUP: String = ".bak"`: Added to the save's path: the save before the last one, and a file that couldn't be read.
- `SAVE_SECONDS: float = 10.0`: Real seconds between saves while there is something new (it also saves on exit).

Also: `PATH: String = "user://lifetime.cfg"`, `DAMAGED: String = ".damaged"`

## Methods

- `add_kills(count: int) -> void`: Counts *count* enemies killed, worth 1 each times every multiplier.
- `set_multiplier(source: StringName, value: float) -> void`: Sets what *source* multiplies the worth of later kills by (1 = nothing).
- `multiplier(source: StringName) -> float`: What *source* multiplies kill worth by (1 if it was never set).
- `multipliers() -> Dictionary[StringName, float]`: A copy of every multiplier that was set, by source.
- `total_multiplier() -> float`: All multipliers together: what one kill is worth now.
- `load_from(path: String) -> void`: Reads the totals from *path*, or from its backup if that file is missing or damaged; with neither they start at 0. Later saves go to *path*.
- `save_if_changed() -> void`: Saves if anything changed since the last save.
- `save() -> void`: Writes the totals. The new file is complete before it replaces the old one, so a crash halfway leaves one good save.

## Private methods

`_ready`, `_exit_tree`, `_read`

## Uses

[MilestoneCatalog](MilestoneCatalog.md)

## Used by

[Main](Main.md)

## Tested by

[test_lifetime_progress](test_lifetime_progress.md), [test_lifetime_scenarios](test_lifetime_scenarios.md), [test_milestones](test_milestones.md)
