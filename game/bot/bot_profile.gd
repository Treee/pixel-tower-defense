class_name BotProfile
extends Resource
## How a BotPlayer plays (user, 2026-12-15): the tuning that makes one bot behave differently
## from another, so test runs can compare play styles. Each profile is a .tres preset in
## game/bot/profiles/ (edit them in the Inspector); BotPlayer.PROFILES lists them and the
## debug panel picks one. How the bot senses the map (rays, depths, hop lengths) stays on
## BotPlayer: that is the same for every profile.

## Shown in the debug panel.
@export var display_name: String = "Balanced"
@export_multiline var description: String = ""

@export_group("Fronts")
## Front turrets wanted: base + per_wave × the wave number.
@export var turrets_base: int = 6
@export var turrets_per_wave: float = 2.5
## The front's turret area grows by this much a wave (px), up to front_radius_max.
@export var front_growth: float = 1.5
@export var front_radius_max: float = 60.0
## Turret mix once unlocked: gun, railgun, mortar, pulse, flame.
@export var mix: PackedFloat32Array = PackedFloat32Array([0.5, 0.2, 0.15, 0.0, 0.15])

@export_group("Economy")
## Ore miners (turrets digging marked rock at the rim): base + one per waves_per_miner waves.
@export var miners_base: int = 1
@export var waves_per_miner: int = 3
@export var max_miners: int = 5
## Below this share of its cap, build power is short: add a generator.
@export_range(0.0, 1.0) var power_low: float = 0.3
## Most generators per turret.
@export var generators_per_turret: float = 0.2
## Rubble kept back from economy upgrades and expeditions.
@export var reserve_rubble: int = 60
## Buys rubble upgrades whenever it can keep the reserve, not only when nothing is left to build.
@export var upgrades_first: bool = false

@export_group("Air")
## From this wave on, a ring of turrets round the core (any turret within the ring counts), all
## round it: the home guard against what the fronts miss, diggers and flyers coming straight,
## and surges from a side with no front yet. air_base + air_per_wave a wave (2026-12-22: with
## only the 4 opening guns at home, surface runs lost 91 core HP to a W8 swarm surge and ~5 a
## digger in W11-W12; 12 supplied Riveters stopped 7 level-11 diggers in a scenario).
@export var air_from_wave: int = 1
@export var air_base: int = 4
@export var air_per_wave: float = 1.0
@export_range(0.0, 1.0) var air_pulse_share: float = 0.35

@export_group("Expedition")
## From this wave on it reaches out toward the nearest nest...
@export var expedition_from_wave: int = 4
## ...once the front has this share of its turrets (then taking turns with them).
@export_range(0.0, 1.0) var expedition_share: float = 0.6
## Turrets guarding each relay out past the rim.
@export var escorts_per_relay: int = 1
## The strike group built in reach of a nest: base + per_wave × the wave number.
@export var strike_base: int = 4
@export var strike_per_wave: float = 0.5
