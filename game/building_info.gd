class_name BuildingInfo
extends RefCounted
## A snapshot of one building (or the core) for the UI: what it is, what state it is in and
## the capabilities it has, as plain fields. Buildings.info() fills it. The inspector and the
## tooltips compose their sections from the has_* flags, so no building kind needs a UI of its
## own and a new kind only has to set the flags that apply.

enum State { BUILT, BLUEPRINT, REBUILDING, RUIN_UNPAID }
## How urgent the status line is: drawn neutral, amber or red.
enum Severity { OK, WARNING, DANGER }

## Ammo below this share of the magazine reads as low.
const LOW_AMMO: float = 0.25

var slot: int = BuildingLayout.NO_BUILDING
## BuildingCatalog kind; -1 for the core.
var kind: int = -1
var is_core: bool = false
var title: String = ""
var description: String = ""
var state: State = State.BUILT
## Build power received and needed (blueprints and ruins being rebuilt).
var build_progress: int = 0
var build_cost: int = 0
## Rubble a ruin waits for before it can be rebuilt.
var rebuild_rubble: int = 0
var hp: float = 0.0
var max_hp: float = 0.0
var connected: bool = true
## Seconds left in the dark after an EMP (0 = not dark).
var dark_seconds: float = 0.0
## The request queues it waits in now ("Repair", "Ammo", "Construction").
var waiting: PackedStringArray = PackedStringArray()

## Turrets: ammo.
var has_ammo: bool = false
var ammo: float = 0.0
var magazine: float = 0.0
## Turrets: effective combat stats (upgrades and level included).
var has_combat: bool = false
var dps: float = 0.0
var reach: float = 0.0
var damage_bonus: float = 0.0
var rate_bonus: float = 0.0
var reach_bonus: float = 0.0
## Turrets and transmitters: earned levels.
var has_level: bool = false
var level: int = 0
var max_level: int = 0
var xp: float = 0.0
## XP the next level needs (0 at the top).
var next_xp: float = 0.0
## What the level gives now, e.g. "damage +10%, fire rate +5%".
var level_bonus: String = ""
## What XP counts, e.g. "damage dealt" or "packets relayed".
var xp_unit: String = ""

## Transmitters: what they picked up and hold until it ships to the core.
var has_store: bool = false
var store_rubble: float = 0.0
var store_ore: float = 0.0
var store_cap: float = 0.0

## Generators and the core: what they make.
var has_output: bool = false
var power_rate: float = 0.0
var packet_rate: float = 0.0

## Relays (core, transmitters): supply discipline and connections in serving order, each
## {id, kind, title, built, relays (connections of a relay below), waiting, load (0-1)}.
var is_relay: bool = false
var supply_mode: String = ""
var connections: Array[Dictionary] = []
## Packets per second its links carry.
var link_rate: float = 0.0

## A refinery: the element it makes (ElementCatalog id), which the player can change.
var has_element: bool = false
var element: int = 0

## The core: overdrive and the three request queues' lengths.
var has_overdrive: bool = false
var overdrive: bool = false
var overdrive_note: String = ""
var queue_counts: PackedInt32Array = PackedInt32Array()


func is_built() -> bool:
	return state == State.BUILT


func is_damaged() -> bool:
	return is_built() and max_hp > 0.0 and hp < max_hp


func is_low_ammo() -> bool:
	return has_ammo and is_built() and magazine > 0.0 and ammo < magazine * LOW_AMMO


func is_store_full() -> bool:
	return has_store and store_cap > 0.0 and (store_rubble >= store_cap or store_ore >= store_cap)


## The one line that says how it is doing, most urgent first.
func status() -> String:
	match state:
		State.RUIN_UNPAID:
			return "Ruin: needs %d rubble to rebuild" % rebuild_rubble
		State.REBUILDING:
			return "Rebuilding: %d / %d build power" % [build_progress, build_cost]
		State.BLUEPRINT:
			if not connected:
				return "Blueprint: not connected"
			return "Blueprint: %d / %d build power" % [build_progress, build_cost]
	if dark_seconds > 0.0:
		return "Dark (EMP): back in %.1f s" % dark_seconds
	if not connected:
		return "Not connected: no supply"
	if has_ammo and ammo < 1.0:
		return "Out of ammo"
	if is_low_ammo():
		return "Low on ammo"
	if is_store_full():
		return "Store full: waiting to ship"
	if is_damaged() and hp < max_hp * 0.5:
		return "Badly damaged"
	return "Working"


func severity() -> Severity:
	match state:
		State.RUIN_UNPAID:
			return Severity.DANGER
		State.REBUILDING:
			return Severity.WARNING
		State.BLUEPRINT:
			return Severity.OK if connected else Severity.WARNING
	if dark_seconds > 0.0 or not connected or (has_ammo and ammo < 1.0) or (is_damaged() and hp < max_hp * 0.5):
		return Severity.DANGER
	if is_low_ammo() or is_store_full():
		return Severity.WARNING
	return Severity.OK
