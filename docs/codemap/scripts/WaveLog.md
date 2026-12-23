# WaveLog

`game/wave_log.gd` · extends `RefCounted`

The per-wave tuning readout: what each wave brought and how the run did against it. A record runs from its wave's start to the next wave's start, so the economy numbers include the break after the fight; the fight's length and the turret count are taken when the wave ends (`finish()`). Pure data, so it can be tested.

## Properties

- `records: Array[Record] = []`

## Methods

- `begin(plan: WavePlan) -> void`: Starts the record for the wave in *plan*.
- `finish(seconds: float, turrets: int, mix: Array[int] = [], dps: float = 0.0, expected_dps: float = 0.0) -> Record`: Ends the current wave's fight after *seconds*, with *turrets* built (*mix*: built turrets per kind, for the burn measurement; *dps* the base's turret damage per second and *expected_dps* the boss curve's, for the power readout).
- `add_ammo(kind: int, power: int) -> void`: Counts build power sent as ammo to a turret of *kind*.
- `add_ruin(_slot: int) -> void`: Counts a building wrecked by enemies.
- `add_acid_ate(units: int) -> void`: Counts pile units acid dissolved.
- `add_repair(power: int) -> void`: Counts build power sent to repair buildings.
- `observe_flow(resource: int, source: String, amount: int) -> void`: Feeds RunState.resource_flowed: rubble income is counted per source.
- `record_of(number: int) -> Record`: The record of wave *number*, or null if it hasn't started.
- `current() -> Record`: The latest record (the wave being fought, or the last one), or null before wave 1.
- `add_kills(count: int) -> void`
- `add_boss_end(note: String) -> void`: Notes how a boss ended (*note*, e.g. "W10 boss killed") in the current record.
- `add_core_damage(amount: int) -> void`
- `observe_resource(resource: int, amount: int) -> void`: Feeds a resource's new total (RunState.resource_changed); the change since the last total counts as earned or spent. The first total of each resource is only remembered.
- `recent_lines(count: int) -> PackedStringArray`: The last *count* records' summaries, oldest first.

## class Record extends `RefCounted`

### Properties

- `wave: int = 0`
- `plan: WavePlan = null`: What the wave brought, as planned (the wave carousel shows past waves from it).
- `counts: Array[int] = []`
- `total_hp: float = 0.0`
- `kills: int = 0`
- `core_damage: int = 0`
- `seconds: float = 0.0`: Seconds from the wave's start to its end (0 until it ends).
- `turrets: int = -1`: Turrets built when the wave ended (-1 until it ends).
- `earned: Array[int] = []`: Per ResourceCatalog id.
- `spent: Array[int] = []`
- `ammo_power: Array[int] = []`: Build power sent as ammo, per turret kind.
- `ruins: int = 0`: Buildings wrecked by enemies (turned into ruins) and build power sent to repair them.
- `repair_power: int = 0`
- `acid_ate: int = 0`: Rubble and ore-bit units acid dissolved from piles on the ground.
- `turret_mix: Array[int] = []`: Built turrets per kind when the wave ended.
- `dps: float = 0.0`: The base's turret damage per second when the wave ended (Buildings.total_dps), and what the boss curve expects at this wave (WaveDirector.expected_dps); 0 = not measured.
- `expected_dps: float = 0.0`
- `rubble_sources: Dictionary[String, int] = {}`: Rubble earned per flow source (RunState sources: "Salvage", "Core pickup", ...).
- `bosses: PackedStringArray = PackedStringArray()`: How each boss that ended during this record went ("W10 boss killed", "W15 boss reached the core with 40% HP"), in order.

### Methods

- `ended() -> bool`
- `burn_summary() -> String`: The measurement line: ammo burned per turret kind (total, turrets, per turret), build power made, and where the rubble came from.
- `summary() -> String`: One line for the overlay and the log.

## Uses

[BuildingCatalog](BuildingCatalog.md), [EnemyCatalog](EnemyCatalog.md), [ResourceCatalog](ResourceCatalog.md), [WavePlan](WavePlan.md)

## Used by

[Hud](Hud.md), [Main](Main.md), [StatisticsText](StatisticsText.md), [StatisticsWindow](StatisticsWindow.md), [WaveCarousel](WaveCarousel.md), [WaveTile](WaveTile.md)

## Tested by

[test_alerts](test_alerts.md), [test_phase5](test_phase5.md), [test_waves](test_waves.md)
