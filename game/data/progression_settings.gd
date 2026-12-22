class_name ProgressionSettings
extends Resource
## Knobs for ProgressionSim, the model that paces the road to a billion kills (DESIGN.md
## "Progression"). One Resource so presets can be saved as .tres files and compared.
## The wave curve defaults match WaveDirector's exports; a unit test checks they stay in step.

@export_group("Wave curve (as WaveDirector)")
@export var base_enemies: int = 20
@export var count_growth: float = 1.25
@export var hp_growth: float = 1.15
@export var taper_from_wave: int = 8
@export var late_count_growth: float = 1.06
@export var late_hp_growth: float = 1.02
@export_range(0.0, 1.0) var count_taper: float = 0.9
@export_range(0.0, 1.0) var hp_taper: float = 0.75
## Waves stop growing in count here (a performance cap); HP and worth carry the growth after.
@export var count_cap: int = 5000
## Average HP of one wave-1 enemy across the kind mix (swarm 1, multipixel 3, ...).
@export var mean_enemy_hp: float = 2.0

@export_group("Wave timing (as WaveDirector)")
@export var break_seconds: float = 12.0
@export var spawn_seconds: float = 8.0
@export var wave_timeout: float = 45.0
@export var timeout_per_enemy: float = 0.06
@export var wave_timeout_max: float = 120.0
## Shortest fight: the time the enemies need to walk in even when they die at once.
@export var min_fight_seconds: float = 40.0
## Game speed the player plays at (1, 2 or 3); hours in the results are real hours.
@export var play_speed: float = 1.0

@export_group("Tiers and worth")
## A wave's enemies go up a tier every this many waves (time).
@export var wave_tier_step: int = 50
## The front reaches the next zone out every this many waves (distance; 0 = no zones).
@export var zone_tier_step: int = 0
## Each tier multiplies an enemy's kills worth by this...
@export var worth_per_tier: float = 1.5
## ...and its HP by this. Above worth_per_tier, kills per damage fall with depth (the wall).
@export var hp_per_tier: float = 2.0
## HP grows smoothly between tiers (hp_per_tier spread over the step) instead of jumping at
## each tier, so walls don't all fall on a tier boundary. Worth still steps (readable badges).
@export var smooth_hp: bool = true
## Every milestone reached adds this to the kill worth multiplier for good (rewards that
## compound; 0.05 = +5% each, about ×4 over the whole ladder).
@export var milestone_worth_bonus: float = 0.05

@export_group("Player power")
## Damage per second scale with an empty tree (set by calibrate_wall unless that is 0).
@export var base_dps: float = 0.2
## How the player's damage grows with the waves of a run:
## dps = base × ((wave + dps_offset_waves) × economy)^dps_exponent. The player builds more
## turrets as the economy grows, but slower than the enemy curve; the offset is the opening
## build (a run doesn't start from zero turrets).
@export var dps_exponent: float = 2.0
@export var dps_offset_waves: float = 10.0
## ProgressionSim.calibrate sets base_dps so an empty tree first loses this wave
## (run 17, by hand, held W40 with no core damage: a lower bound). 0 = keep base_dps.
@export var calibrate_wall: int = 40

@export_group("Run end")
## A run also ends when its points per hour fall below this share of the run's best (the
## player restarts rather than grind on). 0 = only a lost wave ends it.
@export_range(0.0, 1.0) var prestige_below: float = 0.0
## Longest run in hours (a player stops at some point); 0 = no limit.
@export var max_run_hours: float = 0.0
## Tech points are spent after every wave (true, as decided) or only between runs.
@export var spend_mid_run: bool = true

@export_group("Tech tree")
## Damage track: × per level; first level's cost; × cost per level.
@export var damage_per_level: float = 1.25
@export var damage_cost: float = 15000.0
@export var damage_cost_growth: float = 2.2
## Economy track: × per level on the economy (how fast turrets add up over a run).
@export var economy_per_level: float = 1.15
@export var economy_cost: float = 24000.0
@export var economy_cost_growth: float = 2.3
## Kill worth track: × per level on every kill's worth.
@export var worth_per_level: float = 1.1
@export var worth_cost: float = 60000.0
@export var worth_cost_growth: float = 2.5
## Head start track: each level starts runs this many waves later (power as if played them),
## never past this share of the best wave reached.
@export var start_waves_per_level: int = 5
@export var start_cost: float = 150000.0
@export var start_cost_growth: float = 2.6
@export_range(0.0, 1.0) var start_share_of_best: float = 0.5

@export_group("Ascension")
## Lifetime kills that each open one more ascension (milestones; DESIGN.md "Runs and
## ascension"). Empty = no ascensions: every restart is plain.
@export var ascend_at: PackedFloat64Array = [1e4, 1e5, 1e6, 1e7, 1e8, 2e8, 4e8, 6e8, 8e8]
## Each tree track can grow this many levels per ring; every ascension opens one more ring.
## Points past the cap stay banked until then. 0 = no caps.
@export var levels_per_ring: int = 0
## Every ascension multiplies the player's damage and every kill's worth by these, for good
## (the power spike).
@export var ascension_damage: float = 1.0
@export var ascension_worth: float = 1.0
## End the run as soon as an ascension opens (true), or play on to the wall and ascend then.
@export var ascend_at_once: bool = false
## One saved world per ring: at the wall the player holds the deepest wave they can beat
## (keeps earning its kills and researching) instead of losing the run, until an ascension
## opens. false = the first lost wave ends the run (a restart).
@export var hold_at_wall: bool = false

@export_group("Limits")
## The campaign stops at this many lifetime kills, or after this many runs or hours.
@export var goal_kills: float = 1e9
@export var max_runs: int = 500
@export var max_hours: float = 2000.0
