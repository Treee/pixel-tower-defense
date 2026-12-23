# BotProfile

`game/bot/bot_profile.gd` · extends `Resource`

How a BotPlayer plays (user, 2026-12-15): the tuning that makes one bot behave differently from another, so test runs can compare play styles. Each profile is a .tres preset in game/bot/profiles/ (edit them in the Inspector); BotPlayer.PROFILES lists them and the debug panel picks one. How the bot senses the map (rays, depths, hop lengths) stays on BotPlayer: that is the same for every profile.

## Properties

- `@export display_name: String = "Balanced"`: Shown in the debug panel.
- `@export_multiline description: String = ""`
- `@export turrets_base: int = 6`: Front turrets wanted: base + per_wave × the wave number.
- `@export turrets_per_wave: float = 2.5`
- `@export front_growth: float = 1.5`: The front's turret area grows by this much a wave (px), up to front_radius_max.
- `@export front_radius_max: float = 60.0`
- `@export mix: PackedFloat32Array = PackedFloat32Array([0.5, 0.2, 0.15, 0.0, 0.15])`: Turret mix once unlocked: gun, railgun, mortar, pulse, flame.
- `@export miners_base: int = 1`: Ore miners (turrets digging marked rock at the rim): base + one per waves_per_miner waves.
- `@export waves_per_miner: int = 3`
- `@export max_miners: int = 5`
- `@export_range(0.0, 1.0) power_low: float = 0.3`: Below this share of its cap, build power is short: add a generator.
- `@export generators_per_turret: float = 0.2`: Most generators per turret.
- `@export reserve_rubble: int = 60`: Rubble kept back from economy upgrades and expeditions.
- `@export upgrades_first: bool = false`: Buys rubble upgrades whenever it can keep the reserve, not only when nothing is left to build.
- `@export air_from_wave: int = 1`: From this wave on, a ring of turrets round the core (any turret within the ring counts), all round it: the home guard against what the fronts miss, diggers and flyers coming straight, and surges from a side with no front yet. air_base + air_per_wave a wave (2026-12-22: with only the 4 opening guns at home, surface runs lost 91 core HP to a W8 swarm surge and ~5 a digger in W11-W12; 12 supplied Riveters stopped 7 level-11 diggers in a scenario).
- `@export air_base: int = 4`
- `@export air_per_wave: float = 1.0`
- `@export_range(0.0, 1.0) air_pulse_share: float = 0.35`
- `@export expedition_from_wave: int = 4`: From this wave on it reaches out toward the nearest nest...
- `@export_range(0.0, 1.0) expedition_share: float = 0.6`: ...once the front has this share of its turrets (then taking turns with them).
- `@export escorts_per_relay: int = 1`: Turrets guarding each relay out past the rim.
- `@export strike_base: int = 4`: The strike group built in reach of a nest: base + per_wave × the wave number.
- `@export strike_per_wave: float = 0.5`

## In scenes and resources

- `game/bot/profiles/balanced.tres` (resource)
- `game/bot/profiles/expander.tres` (resource)
- `game/bot/profiles/greedy.tres` (resource)

## Used by

[BotPlayer](BotPlayer.md)
