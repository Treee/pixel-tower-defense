# BuildingInfo

`game/building_info.gd` · extends `RefCounted`

A snapshot of one building (or the core) for the UI: what it is, what state it is in and the capabilities it has, as plain fields. Buildings.info() fills it. The inspector and the tooltips compose their sections from the has_* flags, so no building kind needs a UI of its own and a new kind only has to set the flags that apply.

## Properties

- `slot: int = BuildingLayout.NO_BUILDING`
- `kind: int = -1`: BuildingCatalog kind; -1 for the core.
- `is_core: bool = false`
- `title: String = ""`
- `description: String = ""`
- `state: State = State.BUILT`
- `build_progress: int = 0`: Build power received and needed (blueprints and ruins being rebuilt).
- `build_cost: int = 0`
- `rebuild_rubble: int = 0`: Rubble a ruin waits for before it can be rebuilt.
- `hp: float = 0.0`
- `max_hp: float = 0.0`
- `dark_seconds: float = 0.0`: Seconds left in the dark after an EMP (0 = not dark).
- `has_ammo: bool = false`: Turrets: ammo.
- `ammo: float = 0.0`
- `magazine: float = 0.0`
- `has_combat: bool = false`: Turrets: effective combat stats (upgrades and level included).
- `dps: float = 0.0`
- `reach: float = 0.0`
- `damage_bonus: float = 0.0`
- `rate_bonus: float = 0.0`
- `reach_bonus: float = 0.0`
- `has_level: bool = false`: Turrets and transmitters: earned levels.
- `level: int = 0`
- `max_level: int = 0`
- `xp: float = 0.0`
- `next_xp: float = 0.0`: XP the next level needs (0 at the top).
- `level_bonus: String = ""`: What the level gives now, e.g. "damage +10%, fire rate +5%".
- `xp_unit: String = ""`: What XP counts, e.g. "damage dealt" or "build power put in".
- `has_store: bool = false`: Transmitters: what they picked up and hold until it goes to the core (at once while they have power).
- `store_rubble: float = 0.0`
- `store_ore: float = 0.0`
- `store_cap: float = 0.0`
- `has_output: bool = false`: Generators and the core: what they make.
- `power_rate: float = 0.0`
- `has_extraction: bool = false`: Extractors: the gas of the vent under them (VentSpot.Gas, or VentSpot.NONE) and the rubble per second they make of it.
- `vent_gas: int = VentSpot.NONE`
- `rubble_rate: float = 0.0`
- `is_relay: bool = false`: Relays (core, transmitters): build power per second they put into the work in their reach (0 while dark), and how many repairs and blueprints are in reach now.
- `build_rate: float = 0.0`
- `work_count: int = 0`
- `has_element: bool = false`: A refinery: the element it makes (ElementCatalog id), which the player can change.
- `element: int = 0`
- `has_overdrive: bool = false`: The core: overdrive, and what the whole grid has waiting: [repairs, empty turrets, blueprints].
- `overdrive: bool = false`
- `overdrive_note: String = ""`
- `waiting_counts: PackedInt32Array = PackedInt32Array()`

## Constants

- `LOW_AMMO: float = 0.25`: Ammo below this share of the magazine reads as low.

## Enums

- `State { BUILT, BLUEPRINT, REBUILDING, RUIN_UNPAID }`
- `Severity { OK, WARNING, DANGER }`: How urgent the status line is: drawn neutral, amber or red.

## Methods

- `is_built() -> bool`
- `is_damaged() -> bool`
- `is_low_ammo() -> bool`
- `is_store_full() -> bool`
- `status() -> String`: The one line that says how it is doing, most urgent first.
- `severity() -> Severity`

## Uses

[BuildingLayout](BuildingLayout.md), [VentSpot](VentSpot.md)

## Used by

[AlertBoard](AlertBoard.md), [Buildings](Buildings.md), [CursorTooltip](CursorTooltip.md), [Hud](Hud.md), [Inspector](Inspector.md), [InspectorText](InspectorText.md), [Main](Main.md), [SelectionSummary](SelectionSummary.md), [WorldText](WorldText.md)

## Tested by

[test_alerts](test_alerts.md), [test_extractor](test_extractor.md), [test_horde_digger_scenarios](test_horde_digger_scenarios.md), [test_horde_scenarios](test_horde_scenarios.md), [test_inspect_hold](test_inspect_hold.md), [test_inspector](test_inspector.md), [test_world_probe](test_world_probe.md)
