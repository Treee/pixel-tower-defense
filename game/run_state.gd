class_name RunState
extends Node
## The current run's progress: the resources the player holds (see ResourceCatalog, each up to
## a storage cap), upgrade levels and core health. Others read and change it through these
## methods and listen to its signals.

signal resource_changed(resource: int, amount: int)
## [param amount] of [param resource] came in (positive) or went out (negative) because of
## [param source] (e.g. "Salvage", "Upgrades"). Income past the cap comes in, then goes out
## again as LOST, so the flows always add up to the change in the amount held.
signal resource_flowed(resource: int, source: String, amount: int)
signal core_hp_changed(hp: int, max_hp: int)
signal core_destroyed
## An upgrade track (an UpgradeCatalog id) reached [param level] (also sent for every track,
## at level 0, when a run starts).
signal upgrade_changed(track: int, level: int)

@export var start_rubble: int = 300
@export var core_max_hp: int = 100

## The flow source for income lost because the store was full.
const LOST: String = "Lost: store full"
const OTHER: String = "Other"
## The flow source for the Economy track's part of what is picked up.
const TECH: String = "Economy tech"
## The flow source for what a run that skips waves starts with.
const HEAD_START: String = "Head start"

## What the tech tree multiplies income from pickups by (see [method earn]).
var income_scale: float = 1.0

var core_hp: int = 0

# Amount held, indexed by ResourceCatalog id.
var _amounts: Array[int] = []
# Level per upgrade track, indexed by UpgradeCatalog id.
var _levels: Array[int] = []
# Per resource: the part of income_scale's bonus below one whole unit, kept for the next pickup.
var _bonus_carry: Dictionary[int, float] = {}
# Core repair below one whole HP, kept for the next tick.
var _repair_carry: float = 0.0


## Starts a fresh run and announces the starting values.
func reset() -> void:
	_amounts.clear()
	_amounts.resize(ResourceCatalog.count())
	_bonus_carry.clear()
	_levels.clear()
	_levels.resize(UpgradeCatalog.count())
	_amounts[ResourceCatalog.RUBBLE] = mini(start_rubble, capacity_of(ResourceCatalog.RUBBLE))
	_amounts[ResourceCatalog.POWER] = capacity_of(ResourceCatalog.POWER) # A full pool for the first builds.
	core_hp = core_max_hp
	for resource: int in ResourceCatalog.count():
		resource_changed.emit(resource, _amounts[resource])
	for track: int in UpgradeCatalog.count():
		upgrade_changed.emit(track, 0)
	core_hp_changed.emit(core_hp, core_max_hp)


## Cheat for tests and playtests (user, 2026-12-18: tests check behavior, so every turret must
## be usable): unlocks every turret kind without paying.
func unlock_all() -> void:
	for kind: int in BuildingCatalog.TURRET_KINDS:
		unlock(kind)


## Unlocks turret [param kind] without paying (a milestone made it free); returns whether it was
## still locked.
func unlock(kind: int) -> bool:
	if is_unlocked(kind):
		return false
	var track: int = UpgradeCatalog.unlock_track(kind)
	_levels[track] = 1
	upgrade_changed.emit(track, 1)
	return true


func upgrade_level(track: int) -> int:
	return _levels[track] if track < _levels.size() else 0


## What the next level of [param track] costs, in UpgradeCatalog.currency(track).
func upgrade_cost(track: int) -> int:
	return UpgradeCatalog.cost(track, upgrade_level(track))


## Whether the next level of [param track] is for sale now: not maxed, its turret unlocked
## (combat tracks), and affordable.
func can_buy_upgrade(track: int) -> bool:
	var needs: int = UpgradeCatalog.required_unlock(track)
	if needs >= 0 and upgrade_level(needs) == 0:
		return false
	return not UpgradeCatalog.is_maxed(track, upgrade_level(track)) \
		and can_afford(upgrade_cost(track), UpgradeCatalog.currency(track))


## Whether the next level of [param track] costs more than the core can hold of its
## currency, so the matching storage upgrade has to come first.
func needs_storage(track: int) -> bool:
	return not UpgradeCatalog.is_maxed(track, upgrade_level(track)) \
		and upgrade_cost(track) > capacity_of(UpgradeCatalog.currency(track))


## Whether building [param kind] (a BuildingCatalog kind) is allowed: the gun and utility
## buildings always; the other turrets once unlocked.
func is_unlocked(kind: int) -> bool:
	var track: int = UpgradeCatalog.unlock_track(kind)
	return track < 0 or upgrade_level(track) > 0


## Buys the next level of [param track] if possible; returns whether it did.
func buy_upgrade(track: int) -> bool:
	if not can_buy_upgrade(track):
		return false
	spend(upgrade_cost(track), UpgradeCatalog.currency(track), "Upgrades")
	_levels[track] += 1
	upgrade_changed.emit(track, _levels[track])
	return true


func amount_of(resource: int) -> int:
	return _amounts[resource] if resource < _amounts.size() else 0


## Most of [param resource] the core holds (raised by its storage upgrade).
func capacity_of(resource: int) -> int:
	var track: int = UpgradeCatalog.storage_track(resource)
	if track < 0:
		return ResourceCatalog.BASE_CAPACITY[resource]
	return roundi(ResourceCatalog.BASE_CAPACITY[resource] * UpgradeCatalog.scale(track, upgrade_level(track)))


## Room left before [param resource] reaches its cap.
func room_for(resource: int) -> int:
	return maxi(capacity_of(resource) - amount_of(resource), 0)


func can_afford(cost: int, resource: int = ResourceCatalog.RUBBLE) -> bool:
	return amount_of(resource) >= cost


## Spends [param cost] of [param resource] on [param source] if there is enough; returns
## whether it did.
func spend(cost: int, resource: int = ResourceCatalog.RUBBLE, source: String = OTHER) -> bool:
	if not can_afford(cost, resource):
		return false
	_amounts[resource] -= cost
	resource_flowed.emit(resource, source, -cost)
	resource_changed.emit(resource, _amounts[resource])
	return true


## Adds [param amount] of [param resource] from [param source], up to the cap; the rest is
## lost. Returns how much was kept.
func add(resource: int, amount: int, source: String = OTHER) -> int:
	if amount <= 0 or resource >= _amounts.size():
		return 0
	var kept: int = mini(amount, room_for(resource))
	_amounts[resource] += kept
	resource_flowed.emit(resource, source, amount)
	if kept < amount:
		resource_flowed.emit(resource, LOST, kept - amount)
	resource_changed.emit(resource, _amounts[resource])
	return kept


## Adds [param amount] picked up, plus the tech tree's bonus on it (its own source, so the piles
## themselves are still counted once).
func earn(resource: int, amount: int, source: String) -> void:
	add(resource, amount, source)
	var bonus: float = _bonus_carry.get(resource, 0.0) + maxi(amount, 0) * (income_scale - 1.0)
	var whole: int = floori(bonus + 1e-6)
	_bonus_carry[resource] = bonus - whole
	add(resource, whole, TECH)


## Gives a run that skips waves [param amount] of [param resource] to begin with. It may go past
## the cap; nothing more comes in until it is spent below it.
func grant_head_start(resource: int, amount: int) -> void:
	if amount <= 0:
		return
	_amounts[resource] += amount
	resource_flowed.emit(resource, HEAD_START, amount)
	resource_changed.emit(resource, _amounts[resource])


func damage_core(amount: int) -> void:
	if amount <= 0 or core_hp <= 0:
		return
	core_hp = maxi(core_hp - amount, 0)
	core_hp_changed.emit(core_hp, core_max_hp)
	if core_hp == 0:
		core_destroyed.emit()


## Repairs the core for [param delta] seconds at its Core repair level (bought with essence;
## slow on purpose). Partial HP carry over between calls. A destroyed core stays destroyed.
func repair_core(delta: float) -> void:
	var per_minute: float = UpgradeCatalog.core_repair_per_minute(upgrade_level(UpgradeCatalog.CORE_REPAIR))
	if per_minute <= 0.0 or core_hp <= 0 or core_hp >= core_max_hp:
		_repair_carry = 0.0
		return
	_repair_carry += per_minute * delta / 60.0
	var whole: int = floori(_repair_carry)
	if whole <= 0:
		return
	_repair_carry -= whole
	core_hp = mini(core_hp + whole, core_max_hp)
	core_hp_changed.emit(core_hp, core_max_hp)


## Restores the core to full HP (debug cheat). A destroyed core stays destroyed.
func heal_core() -> void:
	if core_hp <= 0:
		return
	core_hp = core_max_hp
	core_hp_changed.emit(core_hp, core_max_hp)
