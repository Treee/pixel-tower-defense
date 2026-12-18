class_name ProgressionSim
extends RefCounted
## A pure-math model of the road to a billion kills (DESIGN.md "Progression"): runs of waves
## against a player whose damage grows over a run and with a persistent tech tree, until a
## wave can't be beaten (the wall); then a fresh run with the tree kept. It answers how long
## each kill milestone takes and how many runs that is, so the curve's knobs can be tuned in
## seconds instead of 100-hour playtests. Knobs: ProgressionSettings.

enum Rarity { COMMON, UNCOMMON, RARE, EPIC, LEGENDARY }
const RARITY_NAMES: PackedStringArray = ["Common", "Uncommon", "Rare", "Epic", "Legendary"]

## The tree tracks the model buys, in this order when costs tie.
enum Track { DAMAGE, ECONOMY, WORTH, START }
const TRACK_NAMES: PackedStringArray = ["Damage", "Economy", "Worth", "Start"]

## Commons sit on these steps within each power of ten (about ×1.25 apart, so they come at a
## steady pace when kills grow exponentially); 2 and 5 are uncommon, 1 is rare (epic at
## 1M, 10M and 100M).
const LADDER_STEPS: PackedFloat64Array = [1.0, 1.2, 1.5, 2.0, 2.5, 3.0, 4.0, 5.0, 6.0, 8.0]


class Milestone:
	var kills: float
	var rarity: Rarity

	func _init(at: float, kind: Rarity) -> void:
		kills = at
		rarity = kind


## A milestone and when the model reached it.
class MilestoneHit:
	var milestone: Milestone
	## Lifetime hours of play when it was reached, and in which run (1 = the first).
	var hours: float
	var run: int


## Levels bought in each Track.
class TechTree:
	var levels: PackedInt32Array = [0, 0, 0, 0]
	## Points earned and not yet spent.
	var points: float = 0.0
	## Ascensions done: each opens a ring of levels and adds the power spike.
	var ascensions: int = 0


## One run's summary.
class RunResult:
	var number: int
	var start_wave: int
	## The last wave beaten.
	var end_wave: int
	## Hours played in this run.
	var hours: float
	## Of those, hours spent holding at the wall (hold_at_wall).
	var held_hours: float
	## Kills by worth earned in this run.
	var kills: float
	## True when a wave was lost (the wall); false when the run was stopped by choice.
	var lost: bool
	## Ascensions done before this run (0 = the first ring).
	var ring: int
	## True when the run ended in an ascension; false for a plain restart.
	var ascended: bool
	## Tree levels at the end of the run.
	var levels: PackedInt32Array


## The whole road: every run and every milestone reached.
class Campaign:
	var runs: Array[RunResult] = []
	var hits: Array[MilestoneHit] = []
	var hours: float = 0.0
	var kills: float = 0.0
	## Lifetime hours at each ascension.
	var ascension_hours: PackedFloat64Array = []
	## Whether goal_kills was reached (or a run, hour or stall limit came first).
	var reached_goal: bool = false


var settings: ProgressionSettings


func _init(knobs: ProgressionSettings = null) -> void:
	settings = knobs if knobs != null else ProgressionSettings.new()
	if settings.calibrate_wall > 0:
		calibrate(settings.calibrate_wall)


## The milestone ladder: 10 a decade from 1k to 100M, then a Legendary every 100M to 1B
## (the ten blocks of the completion bar).
static func ladder() -> Array[Milestone]:
	var list: Array[Milestone] = []
	for decade: int in range(3, 8):
		var scale: float = pow(10.0, decade)
		for step: float in LADDER_STEPS:
			var rarity: Rarity = Rarity.COMMON
			if step == 1.0:
				rarity = Rarity.EPIC if decade >= 6 else Rarity.RARE
			elif step == 2.0 or step == 5.0:
				rarity = Rarity.UNCOMMON
			list.append(Milestone.new(step * scale, rarity))
	list.append(Milestone.new(1e8, Rarity.EPIC))
	for block: int in range(2, 11):
		list.append(Milestone.new(block * 1e8, Rarity.LEGENDARY))
	return list


# --- The wave curve -----------------------------------------------------------------------

## How much [param wave] grows into the next (WaveDirector.growth_after).
func growth_after(wave: int, early: float, late: float, taper: float) -> float:
	if wave < settings.taper_from_wave:
		return early
	return late + (early - late) * pow(taper, wave - settings.taper_from_wave + 1)


## Enemies in each wave and the HP scale of each, from wave 1 to [param last] (index 0 =
## wave 1). Cached: the curve is walked once.
var _counts: PackedFloat64Array = []
var _hp_scales: PackedFloat64Array = []


func _grow_curve(last: int) -> void:
	var count_scale: float = 1.0
	var hp_level: float = 1.0
	if not _counts.is_empty():
		count_scale = _counts[-1] / settings.base_enemies
		hp_level = _hp_scales[-1]
	while _counts.size() < last:
		var wave: int = _counts.size() + 1
		if wave > 1:
			count_scale *= growth_after(wave - 1, settings.count_growth, settings.late_count_growth, settings.count_taper)
			hp_level *= growth_after(wave - 1, settings.hp_growth, settings.late_hp_growth, settings.hp_taper)
		_counts.append(settings.base_enemies * count_scale)
		_hp_scales.append(hp_level)


## Enemies in wave [param wave], before the count cap (rounded like WaveDirector.plan_for).
## Only for waves below ~700 (an int overflows past that).
func uncapped_count(wave: int) -> int:
	_grow_curve(wave)
	return roundi(_counts[wave - 1])


func enemy_count(wave: int) -> int:
	_grow_curve(wave)
	# Capped before rounding: the uncapped count overflows an int past wave ~700.
	return roundi(minf(_counts[wave - 1], settings.count_cap))


## HP scale of one enemy in [param wave] from the wave curve (tier not included).
func hp_scale(wave: int) -> float:
	_grow_curve(wave)
	return _hp_scales[wave - 1]


## Tier of wave [param wave]'s enemies: one per wave_tier_step waves, plus one per
## zone_tier_step waves as the front pushes out.
func tier(wave: int) -> int:
	var t: int = floori(float(wave - 1) / maxi(settings.wave_tier_step, 1))
	if settings.zone_tier_step > 0:
		t += floori(float(wave - 1) / settings.zone_tier_step)
	return t


## Kills one enemy of [param wave] is worth (before the Worth track).
func worth(wave: int) -> float:
	return pow(settings.worth_per_tier, tier(wave))


## The whole wave's HP.
func wave_hp(wave: int) -> float:
	var tiers: float = tier(wave)
	if settings.smooth_hp:
		tiers = float(wave - 1) / maxi(settings.wave_tier_step, 1)
		if settings.zone_tier_step > 0:
			tiers += float(wave - 1) / settings.zone_tier_step
	return enemy_count(wave) * settings.mean_enemy_hp * hp_scale(wave) * pow(settings.hp_per_tier, tiers)


## Seconds a wave may run after its spawn before the next break (WaveDirector.timeout_for).
func timeout(wave: int) -> float:
	return minf(settings.wave_timeout + settings.timeout_per_enemy * enemy_count(wave), maxf(settings.wave_timeout_max, settings.wave_timeout))


# --- The player ---------------------------------------------------------------------------

## Multiplier a Track gives at [param level].
func track_bonus(track: Track, level: int) -> float:
	match track:
		Track.DAMAGE:
			return pow(settings.damage_per_level, level)
		Track.ECONOMY:
			return pow(settings.economy_per_level, level)
		Track.WORTH:
			return pow(settings.worth_per_level, level)
	return 1.0


## Points the next level of [param track] costs at [param level].
func track_cost(track: Track, level: int) -> float:
	match track:
		Track.DAMAGE:
			return settings.damage_cost * pow(settings.damage_cost_growth, level)
		Track.ECONOMY:
			return settings.economy_cost * pow(settings.economy_cost_growth, level)
		Track.WORTH:
			return settings.worth_cost * pow(settings.worth_cost_growth, level)
	return settings.start_cost * pow(settings.start_cost_growth, level)


## The player's damage per second at [param wave] of a run with [param tree].
func dps(wave: int, tree: TechTree) -> float:
	var economy: float = track_bonus(Track.ECONOMY, tree.levels[Track.ECONOMY])
	var spike: float = pow(settings.ascension_damage, tree.ascensions)
	return settings.base_dps * spike * track_bonus(Track.DAMAGE, tree.levels[Track.DAMAGE]) * pow((wave + settings.dps_offset_waves) * economy, settings.dps_exponent)


## Kills one enemy of [param wave] is worth with [param tree] and [param milestones] reached
## (tier, Worth track, ascensions, milestone bonus).
func kill_worth(wave: int, tree: TechTree, milestones: int) -> float:
	var bonus: float = 1.0 + settings.milestone_worth_bonus * milestones
	return worth(wave) * track_bonus(Track.WORTH, tree.levels[Track.WORTH]) * pow(settings.ascension_worth, tree.ascensions) * bonus


## Highest level any track may reach with [param tree]'s ascensions (-1 = no cap).
func level_cap(tree: TechTree) -> int:
	if settings.levels_per_ring <= 0:
		return -1
	return settings.levels_per_ring * (tree.ascensions + 1)


## Ascensions [param kills] lifetime kills have opened.
func ascensions_open(kills: float) -> int:
	var count: int = 0
	for at: float in settings.ascend_at:
		if kills >= at:
			count += 1
	return count


## Seconds the player needs to kill wave [param wave] (at 1x).
func fight_seconds(wave: int, tree: TechTree) -> float:
	return wave_hp(wave) / dps(wave, tree)


## Whether the player beats wave [param wave] before its timeout runs out.
func beats(wave: int, tree: TechTree) -> bool:
	return fight_seconds(wave, tree) <= settings.spawn_seconds + timeout(wave)


## The first wave the player can't beat from wave 1 with [param tree] (the wall).
func wall(tree: TechTree, limit: int = 100000) -> int:
	var wave: int = 1
	while wave < limit and beats(wave, tree):
		wave += 1
	return wave


## Sets settings.base_dps so a player with an empty tree first loses wave
## [param target_wall] (run 17, by hand: W40). Returns the value. The wall moves the
## same way as base_dps, so a halving search finds it.
func calibrate(target_wall: int) -> float:
	var empty: TechTree = TechTree.new()
	var low: float = 1e-6
	var high: float = 1e9
	for step: int in 200:
		settings.base_dps = sqrt(low * high)
		if wall(empty, target_wall + 1) > target_wall:
			high = settings.base_dps
		else:
			low = settings.base_dps
	settings.base_dps = high
	return high


## Real seconds a beaten wave takes, break included.
func wave_seconds(wave: int, tree: TechTree) -> float:
	return (settings.break_seconds + maxf(settings.min_fight_seconds, fight_seconds(wave, tree))) / settings.play_speed


## The wave a new run starts at, from the Start track and the best wave reached so far.
func start_wave(tree: TechTree, best_wave: int) -> int:
	var head: int = tree.levels[Track.START] * settings.start_waves_per_level
	return 1 + mini(head, floori(best_wave * settings.start_share_of_best))


## Spends [param tree]'s points: always the cheapest next level, until none is affordable.
## The Start track only while it would move the start (see start_wave); no track past the
## ring's level cap (the rest stays banked).
func spend(tree: TechTree, best_wave: int) -> void:
	var cap: int = level_cap(tree)
	while true:
		var pick: int = -1
		var pick_cost: float = INF
		for value: int in Track.values():
			var track: Track = value as Track
			if cap >= 0 and tree.levels[track] >= cap:
				continue
			if track == Track.START and start_wave(tree, best_wave) - 1 < tree.levels[Track.START] * settings.start_waves_per_level:
				continue
			var cost: float = track_cost(track, tree.levels[track])
			if cost < pick_cost:
				pick = track
				pick_cost = cost
		if pick < 0 or pick_cost > tree.points:
			return
		tree.points -= pick_cost
		tree.levels[pick] += 1


# --- Runs ---------------------------------------------------------------------------------

## Plays the whole road until goal_kills (or a limit). Every run starts fresh with the tree
## kept, and ends at the first lost wave (or by choice, see ProgressionSettings "Run end").
func play() -> Campaign:
	var campaign: Campaign = Campaign.new()
	var tree: TechTree = TechTree.new()
	var milestones: Array[Milestone] = ladder()
	var next_milestone: int = 0
	var best_wave: int = 0
	while campaign.runs.size() < settings.max_runs and campaign.hours < settings.max_hours:
		var run: RunResult = RunResult.new()
		run.number = campaign.runs.size() + 1
		run.start_wave = start_wave(tree, best_wave)
		run.ring = tree.ascensions
		var wave: int = run.start_wave
		var best_rate: float = 0.0
		while true:
			# The wave fought this step: the next one, or while holding the last one beaten.
			var level: int = wave
			if not beats(wave, tree):
				if settings.hold_at_wall and wave > run.start_wave:
					if ascensions_open(campaign.kills) > tree.ascensions:
						break
					level = wave - 1
				else:
					# The lost wave still costs its time.
					run.hours += (settings.break_seconds + settings.spawn_seconds + timeout(wave)) / settings.play_speed / 3600.0
					run.lost = true
					break
			var seconds: float = wave_seconds(level, tree)
			var kills: float = enemy_count(level) * kill_worth(level, tree, next_milestone)
			run.hours += seconds / 3600.0
			if level < wave:
				run.held_hours += seconds / 3600.0
			run.kills += kills
			run.end_wave = level
			tree.points += kills
			campaign.kills += kills
			while next_milestone < milestones.size() and campaign.kills >= milestones[next_milestone].kills:
				var hit: MilestoneHit = MilestoneHit.new()
				hit.milestone = milestones[next_milestone]
				hit.hours = campaign.hours + run.hours
				hit.run = run.number
				campaign.hits.append(hit)
				next_milestone += 1
			if campaign.kills >= settings.goal_kills:
				break
			if settings.ascend_at_once and ascensions_open(campaign.kills) > tree.ascensions:
				break
			var rate: float = kills / seconds
			best_rate = maxf(best_rate, rate)
			if settings.prestige_below > 0.0 and rate < best_rate * settings.prestige_below:
				break
			if settings.max_run_hours > 0.0 and run.hours >= settings.max_run_hours:
				break
			if campaign.hours + run.hours >= settings.max_hours:
				break
			if settings.spend_mid_run:
				spend(tree, maxi(best_wave, wave))
			if level == wave:
				wave += 1
		best_wave = maxi(best_wave, run.end_wave)
		if ascensions_open(campaign.kills) > tree.ascensions and campaign.kills < settings.goal_kills:
			# One ascension per restart: a new ring opens and the banked points spend at once.
			tree.ascensions += 1
			run.ascended = true
			campaign.ascension_hours.append(campaign.hours + run.hours)
		spend(tree, best_wave)
		run.levels = tree.levels.duplicate()
		campaign.hours += run.hours
		campaign.runs.append(run)
		if campaign.kills >= settings.goal_kills:
			campaign.reached_goal = true
			break
	return campaign


## The campaign as text: one line per run, then one per milestone.
static func report(campaign: Campaign) -> String:
	var lines: PackedStringArray = []
	var plain: int = 0
	for run: RunResult in campaign.runs.slice(0, -1):
		if not run.ascended:
			plain += 1
	lines.append("Runs: %d, %.1f h, %s kills, goal %s; %d ascensions, %d plain restarts" % [campaign.runs.size(), campaign.hours, short_number(campaign.kills),
			"reached" if campaign.reached_goal else "NOT reached", campaign.ascension_hours.size(), plain])
	lines.append("run ring start  end   hours   held   kills      dmg eco worth start")
	for run: RunResult in campaign.runs:
		var ending: String = "  ASCEND" if run.ascended else ""
		if not run.lost and not run.ascended:
			ending += "  (stopped)"
		lines.append("%3d %4d %5d %5d %7.2f %6.2f  %-10s %3d %3d %5d %5d%s" % [run.number, run.ring, run.start_wave, run.end_wave, run.hours, run.held_hours, short_number(run.kills),
				run.levels[Track.DAMAGE], run.levels[Track.ECONOMY], run.levels[Track.WORTH], run.levels[Track.START], ending])
	lines.append("")
	lines.append("milestone  rarity      hours   run  gap(h)")
	var last: float = 0.0
	for hit: MilestoneHit in campaign.hits:
		lines.append("%-9s  %-10s %6.1f  %4d  %6.2f" % [short_number(hit.milestone.kills), RARITY_NAMES[hit.milestone.rarity], hit.hours, hit.run, hit.hours - last])
		last = hit.hours
	return "\n".join(lines)


## 1200 -> "1.2k", 3e6 -> "3M".
static func short_number(value: float) -> String:
	var units: Array[String] = ["", "k", "M", "B", "T"]
	var index: int = 0
	while absf(value) >= 1000.0 and index < units.size() - 1:
		value /= 1000.0
		index += 1
	var text: String = ("%.1f" % value).trim_suffix(".0")
	return text + units[index]
