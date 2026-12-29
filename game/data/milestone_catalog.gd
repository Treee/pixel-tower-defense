class_name MilestoneCatalog
extends RefCounted
## The milestone ladder (DESIGN.md "Milestone ladder" and "Progression: the first slice"): steps
## of lifetime worth, each with a fixed reward. The bigger early ones make a turret free from the
## start of every run (TURRETS); every other one gives tech points. What a player has is always
## worked out from their lifetime worth (turrets_at, points_at) and never saved by itself, so a
## reward can't be lost or given twice, and changing the ladder reaches old saves too.

enum Rarity { COMMON, UNCOMMON, RARE, EPIC, LEGENDARY }
const RARITY_NAMES: PackedStringArray = ["Common", "Uncommon", "Rare", "Epic", "Legendary"]
const RARITY_COLORS: Array[Color] = [Color(0.867, 0.863, 0.831), Color(0.573, 0.675, 0.506),
	Color(0.47, 0.66, 0.85), Color(0.75, 0.56, 0.88), Color(0.95, 0.72, 0.35)]

## The steps in every decade from FIRST_DECADE (10^3) up to 100M: about ×1.25 apart, so they come
## at a steady pace while kills grow exponentially.
const STEPS: PackedFloat64Array = [1.0, 1.2, 1.5, 2.0, 2.5, 3.0, 4.0, 5.0, 6.0, 8.0]
const FIRST_DECADE: int = 3
const LAST_DECADE: int = 7
## From 100M on there is one every BLOCK, up to BLOCKS of them (a billion).
const BLOCK: float = 1e8
const BLOCKS: int = 10
## The turret (a BuildingCatalog kind) a milestone makes free for good, by its worth (Claude's
## first pass, to tune).
const TURRETS: Dictionary[int, int] = {
	2_000: BuildingCatalog.RAIL,
	5_000: BuildingCatalog.MORTAR,
	10_000: BuildingCatalog.PULSE,
	20_000: BuildingCatalog.FLAME,
}
## A milestone without a turret gives this share of its worth in tech points (kills earn points
## by worth too, #55; this is a bonus on top; first pass, to tune).
const POINTS_SHARE: float = 0.05


class Milestone:
	extends RefCounted
	## The lifetime worth it is reached at.
	var worth: float
	var rarity: Rarity
	## The turret kind it makes free from the start of every run, or -1.
	var turret: int = -1
	## Tech points it gives.
	var points: int = 0

	func _init(at: float, kind: Rarity) -> void:
		worth = at
		rarity = kind


static var _ladder: Array[Milestone] = []


## Every milestone, lowest first (shared: don't change it).
static func ladder() -> Array[Milestone]:
	if _ladder.is_empty():
		_ladder = _build()
	return _ladder


## The first milestone above [param worth], or null past the last.
static func next_after(worth: float) -> Milestone:
	for milestone: Milestone in ladder():
		if milestone.worth > worth:
			return milestone
	return null


## The milestones reached when the lifetime worth goes from [param before] to [param after].
static func between(before: float, after: float) -> Array[Milestone]:
	var reached: Array[Milestone] = []
	for milestone: Milestone in ladder():
		if milestone.worth > after:
			break
		if milestone.worth > before:
			reached.append(milestone)
	return reached


## The turret kinds that are free from the start of a run at lifetime [param worth].
static func turrets_at(worth: float) -> Array[int]:
	var kinds: Array[int] = []
	for milestone: Milestone in between(0.0, worth):
		if milestone.turret >= 0:
			kinds.append(milestone.turret)
	return kinds


## The tech points all milestones up to lifetime [param worth] gave.
static func points_at(worth: float) -> int:
	var points: int = 0
	for milestone: Milestone in between(0.0, worth):
		points += milestone.points
	return points


## How far [param worth] is from the last milestone (0) to the next (1); 1 past the last.
static func progress(worth: float) -> float:
	var last: float = 0.0
	for milestone: Milestone in ladder():
		if milestone.worth > worth:
			return (worth - last) / (milestone.worth - last)
		last = milestone.worth
	return 1.0


static func _build() -> Array[Milestone]:
	var list: Array[Milestone] = []
	for decade: int in range(FIRST_DECADE, LAST_DECADE + 1):
		for step: float in STEPS:
			var rarity: Rarity = Rarity.COMMON
			if step == 1.0:
				rarity = Rarity.EPIC if decade >= 6 else Rarity.RARE
			elif step == 2.0 or step == 5.0:
				rarity = Rarity.UNCOMMON
			list.append(Milestone.new(roundf(step * pow(10.0, decade)), rarity))
	for block: int in range(1, BLOCKS + 1):
		list.append(Milestone.new(block * BLOCK, Rarity.EPIC if block == 1 else Rarity.LEGENDARY))
	for milestone: Milestone in list:
		milestone.turret = TURRETS.get(int(milestone.worth), -1)
		if milestone.turret < 0:
			milestone.points = roundi(milestone.worth * POINTS_SHARE)
	return list
