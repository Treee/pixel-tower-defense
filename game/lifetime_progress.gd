class_name LifetimeProgress
extends Node
## What the player has earned over all runs (autoload `Lifetime`; DESIGN.md "Progression: the
## first slice"), saved in user://. Three things are kept apart (user, 2026-12-29):
## - [member kills]: the real number of enemies killed, never multiplied;
## - [member worth]: what those kills were worth when they fell, which milestones and the road to
##   a billion count;
## - the multipliers, each by its source ([method set_multiplier]). They aren't saved: whoever owns
##   one sets it again on start (the Worth track's, TECH, is set here).
## It also keeps the tech tree's levels (TechCatalog). Tech points aren't saved: they are what the
## worth and the milestones gave less what the levels cost ([method points]), so spending never
## lowers a total, and new prices or milestones reach old saves too.
## Main adds a run's kills. Saving goes through a temporary file and keeps the previous save as a
## backup; a damaged file is set aside, not deleted.

## [member kills] or [member worth] changed.
signal totals_changed(kills: int, worth: float)
## The multiplier from [param source] changed.
signal multiplier_changed(source: StringName, value: float)
## [member worth] just passed [param milestone] (sent once each, lowest first; loading sends none).
signal milestone_reached(milestone: MilestoneCatalog.Milestone)
## Tech [param track] is at [param level] now (also sent for every track after loading).
signal tech_changed(track: TechCatalog.Track, level: int)

const PATH: String = "user://lifetime.cfg"
## Added to the save's path: the save before the last one, and a file that couldn't be read.
const BACKUP: String = ".bak"
const DAMAGED: String = ".damaged"
## Added to the save's path: the progress [method reset] threw away.
const BEFORE_RESET: String = ".before_reset"
## Real seconds between saves while there is something new (it also saves on exit).
const SAVE_SECONDS: float = 10.0
const _TEMPORARY: String = ".tmp"
const _TOTALS: String = "totals"
const _TECH: String = "tech"
## The multiplier the Worth track sets.
const TECH: StringName = &"tech"

## Enemies killed over all runs.
var kills: int = 0
## What they were worth in all, each at the multipliers of its moment.
var worth: float = 0.0
## Off, kills are ignored (automated playtests switch it off).
var recording: bool = true
var _multipliers: Dictionary[StringName, float] = {}
# Level per TechCatalog.Track.
var _tech: PackedInt32Array = _no_tech()
var _path: String = PATH
var _unsaved: bool = false


func _ready() -> void:
	load_from(PATH)
	var timer: Timer = Timer.new()
	timer.wait_time = SAVE_SECONDS
	timer.ignore_time_scale = true # The game pauses with Engine.time_scale 0.
	timer.autostart = true
	timer.timeout.connect(save_if_changed)
	add_child(timer)


func _exit_tree() -> void:
	save_if_changed()


## Counts [param count] enemies killed, worth 1 each times every multiplier.
func add_kills(count: int) -> void:
	if count <= 0 or not recording:
		return
	var before: float = worth
	kills += count
	worth += count * total_multiplier()
	_unsaved = true
	totals_changed.emit(kills, worth)
	for milestone: MilestoneCatalog.Milestone in MilestoneCatalog.between(before, worth):
		milestone_reached.emit(milestone)


## Sets what [param source] multiplies the worth of later kills by (1 = nothing).
func set_multiplier(source: StringName, value: float) -> void:
	if multiplier(source) == value:
		return
	_multipliers[source] = value
	multiplier_changed.emit(source, value)


## What [param source] multiplies kill worth by (1 if it was never set).
func multiplier(source: StringName) -> float:
	return _multipliers.get(source, 1.0)


## A copy of every multiplier that was set, by source.
func multipliers() -> Dictionary[StringName, float]:
	return _multipliers.duplicate()


## All multipliers together: what one kill is worth now.
func total_multiplier() -> float:
	var product: float = 1.0
	for source: StringName in _multipliers:
		product *= _multipliers[source]
	return product


func tech_level(track: TechCatalog.Track) -> int:
	return _tech[track]


## Tech points earned over all runs: one per kill worth, and what milestones gave.
func points_earned() -> int:
	return floori(worth) + MilestoneCatalog.points_at(worth)


## Tech points to spend. (Never below 0: if prices went up, the levels stay and the rest is
## earned back first.)
func points() -> int:
	var spent: int = 0
	for track: TechCatalog.Track in TechCatalog.Track.values():
		spent += TechCatalog.total_cost(track, _tech[track])
	return maxi(points_earned() - spent, 0)


## Whether the next level of [param track] can be bought now.
func can_buy_tech(track: TechCatalog.Track) -> bool:
	return not TechCatalog.is_maxed(_tech[track]) and points() >= TechCatalog.cost(track, _tech[track])


## How many tracks have a level that can be bought now.
func affordable_tech() -> int:
	var tracks: int = 0
	for track: TechCatalog.Track in TechCatalog.Track.values():
		if can_buy_tech(track):
			tracks += 1
	return tracks


## Buys the next level of [param track] if possible and saves at once; returns whether it did.
func buy_tech(track: TechCatalog.Track) -> bool:
	if not can_buy_tech(track):
		return false
	_tech[track] += 1
	_apply_worth_track()
	tech_changed.emit(track, _tech[track])
	save()
	return true


func _apply_worth_track() -> void:
	set_multiplier(TECH, TechCatalog.scale(TechCatalog.Track.WORTH, _tech[TechCatalog.Track.WORTH]))


static func _no_tech() -> PackedInt32Array:
	var levels: PackedInt32Array = []
	levels.resize(TechCatalog.count())
	return levels


## Reads the totals and tech levels from [param path], or from its backup if that file is missing or damaged;
## with neither they start at 0. Later saves go to [param path].
func load_from(path: String) -> void:
	_path = path
	kills = 0
	worth = 0.0
	_tech = _no_tech()
	_unsaved = false
	for candidate: String in [path, path + BACKUP]:
		if not FileAccess.file_exists(candidate):
			continue
		if _read(candidate):
			break
		push_warning("%s is damaged; kept as %s" % [candidate, candidate + DAMAGED])
		DirAccess.rename_absolute(candidate, candidate + DAMAGED)
	_apply_worth_track()
	totals_changed.emit(kills, worth)
	for track: TechCatalog.Track in TechCatalog.Track.values():
		tech_changed.emit(track, _tech[track])


## Starts over: no kills, worth or tech levels. The progress so far is kept as a file next to the
## save (BEFORE_RESET). Returns false, changing nothing, if that copy couldn't be written.
func reset() -> bool:
	save_if_changed()
	if FileAccess.file_exists(_path):
		var error: Error = DirAccess.copy_absolute(_path, _path + BEFORE_RESET)
		if error != OK:
			push_warning("Couldn't keep the old progress, so it wasn't reset: %s" % error_string(error))
			return false
	kills = 0
	worth = 0.0
	_tech = _no_tech()
	save()
	_apply_worth_track()
	totals_changed.emit(kills, worth)
	for track: TechCatalog.Track in TechCatalog.Track.values():
		tech_changed.emit(track, 0)
	return true


## Saves if anything changed since the last save.
func save_if_changed() -> void:
	if _unsaved:
		save()


## Writes the totals and tech levels. The new file is complete before it replaces the old one, so a crash
## halfway leaves one good save.
func save() -> void:
	var file: ConfigFile = ConfigFile.new()
	if FileAccess.file_exists(_path):
		file.load(_path) # Keeps sections other builds wrote.
	file.set_value(_TOTALS, "kills", kills)
	file.set_value(_TOTALS, "worth", worth)
	for track: int in _tech.size():
		file.set_value(_TECH, TechCatalog.KEYS[track], _tech[track])
	var error: Error = file.save(_path + _TEMPORARY)
	if error == OK and FileAccess.file_exists(_path):
		error = DirAccess.rename_absolute(_path, _path + BACKUP)
	if error == OK:
		error = DirAccess.rename_absolute(_path + _TEMPORARY, _path)
	if error != OK:
		push_warning("Couldn't save lifetime progress: %s" % error_string(error))
		return
	_unsaved = false


# Takes the totals and tech levels from the file at [param path]; false, changing nothing, if they
# aren't valid. A save from before the tech tree has no levels.
func _read(path: String) -> bool:
	var file: ConfigFile = ConfigFile.new()
	if file.load(path) != OK:
		return false
	var saved_kills: Variant = file.get_value(_TOTALS, "kills", null)
	var saved_worth: Variant = file.get_value(_TOTALS, "worth", null)
	if not saved_kills is int or not saved_worth is float:
		return false
	if saved_kills < 0 or saved_worth < 0.0 or not is_finite(saved_worth):
		return false
	var saved_tech: PackedInt32Array = _no_tech()
	for track: int in saved_tech.size():
		var level: Variant = file.get_value(_TECH, TechCatalog.KEYS[track], 0)
		if not level is int or level < 0:
			return false
		saved_tech[track] = mini(level, TechCatalog.max_level())
	kills = saved_kills
	worth = saved_worth
	_tech = saved_tech
	return true
