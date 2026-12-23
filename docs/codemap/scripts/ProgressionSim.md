# ProgressionSim

`game/tools/progression_sim.gd` · extends `RefCounted`

A pure-math model of the road to a billion kills (DESIGN.md "Progression"): runs of waves against a player whose damage grows over a run and with a persistent tech tree, until a wave can't be beaten (the wall); then a fresh run with the tree kept. It answers how long each kill milestone takes and how many runs that is, so the curve's knobs can be tuned in seconds instead of 100-hour playtests. Knobs: ProgressionSettings.

## Properties

- `settings: ProgressionSettings`

## Constants

- `LADDER_STEPS: PackedFloat64Array = [1.0, 1.2, 1.5, 2.0, 2.5, 3.0, 4.0, 5.0, 6.0, 8.0]`: Commons sit on these steps within each power of ten (about ×1.25 apart, so they come at a steady pace when kills grow exponentially); 2 and 5 are uncommon, 1 is rare (epic at 1M, 10M and 100M).

Also: `RARITY_NAMES: PackedStringArray`, `TRACK_NAMES: PackedStringArray = ["Damage", "Economy", "Worth", "Start"]`

## Enums

- `Rarity { COMMON, UNCOMMON, RARE, EPIC, LEGENDARY }`
- `Track { DAMAGE, ECONOMY, WORTH, START }`: The tree tracks the model buys, in this order when costs tie.

## Methods

- `_init(knobs: ProgressionSettings = null) -> void`
- `static ladder() -> Array[Milestone]`: The milestone ladder: 10 a decade from 1k to 100M, then a Legendary every 100M to 1B (the ten blocks of the completion bar).
- `growth_after(wave: int, early: float, late: float, taper: float) -> float`: How much *wave* grows into the next (WaveDirector.growth_after).
- `uncapped_count(wave: int) -> int`: Enemies in wave *wave*, before the count cap (rounded like WaveDirector.plan_for). Only for waves below ~700 (an int overflows past that).
- `enemy_count(wave: int) -> int`
- `hp_scale(wave: int) -> float`: HP scale of one enemy in *wave* from the wave curve (tier not included).
- `tier(wave: int) -> int`: Tier of wave *wave*'s enemies: one per wave_tier_step waves, plus one per zone_tier_step waves as the front pushes out.
- `worth(wave: int) -> float`: Kills one enemy of *wave* is worth (before the Worth track).
- `wave_hp(wave: int) -> float`: The whole wave's HP.
- `timeout(wave: int) -> float`: Seconds a wave may run after its spawn before the next break (WaveDirector.timeout_for).
- `track_bonus(track: Track, level: int) -> float`: Multiplier a Track gives at *level*.
- `track_cost(track: Track, level: int) -> float`: Points the next level of *track* costs at *level*.
- `dps(wave: int, tree: TechTree) -> float`: The player's damage per second at *wave* of a run with *tree*.
- `kill_worth(wave: int, tree: TechTree, milestones: int) -> float`: Kills one enemy of *wave* is worth with *tree* and *milestones* reached (tier, Worth track, ascensions, milestone bonus).
- `level_cap(tree: TechTree) -> int`: Highest level any track may reach with *tree*'s ascensions (-1 = no cap).
- `ascensions_open(kills: float) -> int`: Ascensions *kills* lifetime kills have opened.
- `fight_seconds(wave: int, tree: TechTree) -> float`: Seconds the player needs to kill wave *wave* (at 1x).
- `beats(wave: int, tree: TechTree) -> bool`: Whether the player beats wave *wave* before its timeout runs out.
- `wall(tree: TechTree, limit: int = 100000) -> int`: The first wave the player can't beat from wave 1 with *tree* (the wall).
- `calibrate(target_wall: int) -> float`: Sets settings.base_dps so a player with an empty tree first loses wave *target_wall* (run 17, by hand: W40). Returns the value. The wall moves the same way as base_dps, so a halving search finds it.
- `wave_seconds(wave: int, tree: TechTree) -> float`: Real seconds a beaten wave takes, break included.
- `start_wave(tree: TechTree, best_wave: int) -> int`: The wave a new run starts at, from the Start track and the best wave reached so far.
- `spend(tree: TechTree, best_wave: int) -> void`: Spends *tree*'s points: always the cheapest next level, until none is affordable. The Start track only while it would move the start (see start_wave); no track past the ring's level cap (the rest stays banked).
- `play() -> Campaign`: Plays the whole road until goal_kills (or a limit). Every run starts fresh with the tree kept, and ends at the first lost wave (or by choice, see ProgressionSettings "Run end").
- `static report(campaign: Campaign) -> String`: The campaign as text: one line per run, then one per milestone.
- `static short_number(value: float) -> String`: 1200 -> "1.2k", 3e6 -> "3M".

## Private methods

`_grow_curve`

## class Milestone

### Properties

- `kills: float`
- `rarity: Rarity`

### Methods

- `_init(at: float, kind: Rarity) -> void`

## class MilestoneHit

A milestone and when the model reached it.

### Properties

- `milestone: Milestone`
- `hours: float`: Lifetime hours of play when it was reached, and in which run (1 = the first).
- `run: int`

## class TechTree

Levels bought in each Track.

### Properties

- `levels: PackedInt32Array = [0, 0, 0, 0]`
- `points: float = 0.0`: Points earned and not yet spent.
- `ascensions: int = 0`: Ascensions done: each opens a ring of levels and adds the power spike.

## class RunResult

One run's summary.

### Properties

- `number: int`
- `start_wave: int`
- `end_wave: int`: The last wave beaten.
- `hours: float`: Hours played in this run.
- `held_hours: float`: Of those, hours spent holding at the wall (hold_at_wall).
- `kills: float`: Kills by worth earned in this run.
- `lost: bool`: True when a wave was lost (the wall); false when the run was stopped by choice.
- `ring: int`: Ascensions done before this run (0 = the first ring).
- `ascended: bool`: True when the run ended in an ascension; false for a plain restart.
- `levels: PackedInt32Array`: Tree levels at the end of the run.

## class Campaign

The whole road: every run and every milestone reached.

### Properties

- `runs: Array[RunResult] = []`
- `hits: Array[MilestoneHit] = []`
- `hours: float = 0.0`
- `kills: float = 0.0`
- `ascension_hours: PackedFloat64Array = []`: Lifetime hours at each ascension.
- `reached_goal: bool = false`: Whether goal_kills was reached (or a run, hour or stall limit came first).

## Uses

[ProgressionSettings](ProgressionSettings.md)

## Used by

[progression_sim_cli](progression_sim_cli.md), [progression_sim_runner](progression_sim_runner.md)

## Tested by

[test_progression_sim](test_progression_sim.md)
