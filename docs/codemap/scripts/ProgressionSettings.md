# ProgressionSettings

`game/data/progression_settings.gd` · extends `Resource`

Knobs for ProgressionSim, the model that paces the road to a billion kills (DESIGN.md "Progression"). One Resource so presets can be saved as .tres files and compared. The wave curve defaults match WaveDirector's exports; a unit test checks they stay in step.

## Properties

- `@export base_enemies: int = 20`
- `@export count_growth: float = 1.25`
- `@export hp_growth: float = 1.15`
- `@export taper_from_wave: int = 8`
- `@export late_count_growth: float = 1.06`
- `@export late_hp_growth: float = 1.02`
- `@export_range(0.0, 1.0) count_taper: float = 0.9`
- `@export_range(0.0, 1.0) hp_taper: float = 0.75`
- `@export count_cap: int = 5000`: Waves stop growing in count here (a performance cap); HP and worth carry the growth after.
- `@export mean_enemy_hp: float = 2.0`: Average HP of one wave-1 enemy across the kind mix (swarm 1, multipixel 3, ...).
- `@export break_seconds: float = 12.0`
- `@export spawn_seconds: float = 8.0`
- `@export wave_timeout: float = 45.0`
- `@export timeout_per_enemy: float = 0.06`
- `@export wave_timeout_max: float = 120.0`
- `@export min_fight_seconds: float = 40.0`: Shortest fight: the time the enemies need to walk in even when they die at once.
- `@export play_speed: float = 1.0`: Game speed the player plays at (1, 2 or 3); hours in the results are real hours.
- `@export wave_tier_step: int = 50`: A wave's enemies go up a tier every this many waves (time).
- `@export zone_tier_step: int = 0`: The front reaches the next zone out every this many waves (distance; 0 = no zones).
- `@export worth_per_tier: float = 1.5`: Each tier multiplies an enemy's kills worth by this...
- `@export hp_per_tier: float = 2.0`: ...and its HP by this. Above worth_per_tier, kills per damage fall with depth (the wall).
- `@export smooth_hp: bool = true`: HP grows smoothly between tiers (hp_per_tier spread over the step) instead of jumping at each tier, so walls don't all fall on a tier boundary. Worth still steps (readable badges).
- `@export milestone_worth_bonus: float = 0.05`: Every milestone reached adds this to the kill worth multiplier for good (rewards that compound; 0.05 = +5% each, about ×4 over the whole ladder).
- `@export base_dps: float = 0.2`: Damage per second scale with an empty tree (set by calibrate_wall unless that is 0).
- `@export dps_exponent: float = 2.0`: How the player's damage grows with the waves of a run: dps = base × ((wave + dps_offset_waves) × economy)^dps_exponent. The player builds more turrets as the economy grows, but slower than the enemy curve; the offset is the opening build (a run doesn't start from zero turrets).
- `@export dps_offset_waves: float = 10.0`
- `@export calibrate_wall: int = 40`: ProgressionSim.calibrate sets base_dps so an empty tree first loses this wave (run 17, by hand, held W40 with no core damage: a lower bound). 0 = keep base_dps.
- `@export_range(0.0, 1.0) prestige_below: float = 0.0`: A run also ends when its points per hour fall below this share of the run's best (the player restarts rather than grind on). 0 = only a lost wave ends it.
- `@export max_run_hours: float = 0.0`: Longest run in hours (a player stops at some point); 0 = no limit.
- `@export spend_mid_run: bool = true`: Tech points are spent after every wave (true, as decided) or only between runs.
- `@export damage_per_level: float = 1.25`: Damage track: × per level; first level's cost; × cost per level.
- `@export damage_cost: float = 15000.0`
- `@export damage_cost_growth: float = 2.2`
- `@export economy_per_level: float = 1.15`: Economy track: × per level on the economy (how fast turrets add up over a run).
- `@export economy_cost: float = 24000.0`
- `@export economy_cost_growth: float = 2.3`
- `@export worth_per_level: float = 1.1`: Kill worth track: × per level on every kill's worth.
- `@export worth_cost: float = 60000.0`
- `@export worth_cost_growth: float = 2.5`
- `@export start_waves_per_level: int = 5`: Head start track: each level starts runs this many waves later (power as if played them), never past this share of the best wave reached.
- `@export start_cost: float = 150000.0`
- `@export start_cost_growth: float = 2.6`
- `@export_range(0.0, 1.0) start_share_of_best: float = 0.5`
- `@export ascend_at: PackedFloat64Array = [1e4, 1e5, 1e6, 1e7, 1e8, 2e8, 4e8, 6e8, 8e8]`: Lifetime kills that each open one more ascension (milestones; DESIGN.md "Runs and ascension"). Empty = no ascensions: every restart is plain.
- `@export levels_per_ring: int = 0`: Each tree track can grow this many levels per ring; every ascension opens one more ring. Points past the cap stay banked until then. 0 = no caps.
- `@export ascension_damage: float = 1.0`: Every ascension multiplies the player's damage and every kill's worth by these, for good (the power spike).
- `@export ascension_worth: float = 1.0`
- `@export ascend_at_once: bool = false`: End the run as soon as an ascension opens (true), or play on to the wall and ascend then.
- `@export hold_at_wall: bool = false`: One saved world per ring: at the wall the player holds the deepest wave they can beat (keeps earning its kills and researching) instead of losing the run, until an ascension opens. false = the first lost wave ends the run (a restart).
- `@export goal_kills: float = 1e9`: The campaign stops at this many lifetime kills, or after this many runs or hours.
- `@export max_runs: int = 500`
- `@export max_hours: float = 2000.0`

## In scenes and resources

- `game/data/progression_default.tres` (resource)

## Used by

[progression_sim_cli](progression_sim_cli.md), [progression_sim_runner](progression_sim_runner.md), [ProgressionSim](ProgressionSim.md), [TechCatalog](TechCatalog.md)

## Tested by

[test_progression_sim](test_progression_sim.md)
