class_name DenDirector
extends Node
## Dens (user, 2026-12-15): dormant enemy buildings out in the land beyond the cocoon, each
## holding a sleeping horde of hundreds or thousands. A den wakes when it is hit or any building comes within
## wake_radius; then it pours its horde out at a rate that ramps up to max_rate and holds until
## it is empty. Its enemies are at the current wave's level, but each den has its own
## composition (rolled per den; at waking limited to what the wave allows, see waves).
## Den bosses (user, 2026-12-17): a den can't be hurt (the GPU ignores damage on it). Once its
## last enemy is out, its boss climbs out (boss_released: a big version of its main kind with
## boss_share of the horde's HP, carrying essence), and crumble_seconds later the den crumbles
## (the GPU kills it: rubble, no essence). The boss spills its essence where it dies.
##
## The GPU owns the dens (reserved agents, structure slots after the nests; see
## GpuWorld.place_den) and spawns the hordes around them (GpuWorld.set_den_horde): this node
## decides when and how many, and hears where they went and when they died ([method report]).

## Asks the world to put den [param index] on the map near [param angle], asleep.
signal den_requested(index: int, angle: float, hp: float, size: int, worth: float)
## Den [param index] changes its look: awake (pouring out), or empty (the GPU then destroys
## it, and [method report] hears of it).
signal den_state_changed(index: int, hp: float, size: int, worth: float, awake: bool, empty: bool)
## Horde group [param group] now holds den [param index]'s [param variants] at [param hp_scale].
signal horde_loaded(group: int, variants: Array[EnemyVariant], hp_scale: float, index: int)
## Spawn [param counts] (one per variant of horde group [param group]) around its den.
signal horde_spawn_requested(group: int, counts: Array[int])
## Den [param index] at [param at] woke with a horde of [param horde].
signal den_woke(index: int, at: Vector2, horde: int)
## Sleeping den [param index] at [param at] grew restless past stir_at: noise will wake it soon.
signal den_stirring(index: int, at: Vector2)
## Den [param index] crumbled at [param at] (gone from the map).
signal den_destroyed(index: int, at: Vector2)
## Den [param index]'s horde is out: spawn [param boss] (at [param hp_scale]) around it, in the
## den's own boss slot.
signal boss_released(index: int, boss: EnemyVariant, hp_scale: float)

## EMPTY: its horde and boss are out; it crumbles soon.
enum State { ASLEEP, WAITING, POURING, EMPTY }

## Most dens (GpuWorld.DEN_SLOTS); their structure slots start after the nests' (NEST_SLOTS).
const MAX_DENS: int = 16
const FIRST_SLOT: int = 8
## Hordes pouring out at once, and variants per horde (GpuWorld.DEN_GROUPS, DEN_GROUP_SIZE): a
## den that wakes while all groups are busy waits its turn.
const GROUPS: int = 4
const GROUP_SIZE: int = 3

@export_group("Difficulty")
## Dens at the start of a run: a random count between these.
@export_range(0, 16) var min_dens: int = 6
@export_range(0, 16) var max_dens: int = 10
## A horde holds this many times the current wave's enemy count (each den rolls between
## 1 - horde_spread and 1 + horde_spread of it), at least min_horde.
@export var horde_waves: float = 8.0
@export_range(0.0, 0.9) var horde_spread: float = 0.5
@export var min_horde: int = 150
## A building this close wakes a den (px, to its center).
@export var wake_radius: float = 40.0
@export_group("Noise")
## Noise (NoiseMap level in the den's cell) that fills a den's restlessness fastest; under
## noise_calm it calms down instead.
@export var noise_full: float = 20.0
@export var noise_calm: float = 1.0
## Seconds of full noise that take a den from calm to awake, and of quiet that calm it fully.
@export var fill_seconds: float = 150.0
@export var calm_seconds: float = 240.0
## Restlessness at which a den shows as stirring (an alert and its hover text).
@export_range(0.0, 1.0) var stir_at: float = 0.5
## Off, noise never wakes a den: only a hit or a building near it does (main's noise_on).
var hears_noise: bool = true
@export_group("Pouring out")
## Like a tap opening (user, 2026-12-15: "slow at first then eventually at maximum rate"):
## start_rate enemies per second when a den wakes, easing in (squared) to max_rate over
## ramp_seconds, then max_rate until empty. Was 2/s climbing 1.5/s every second to 30/s,
## which let most of a horde out in the first minute.
@export var start_rate: float = 0.5
@export var ramp_seconds: float = 90.0
@export var max_rate: float = 15.0
@export_group("Den")
## The den body's HP record (it can't be hurt; the GPU only needs it alive).
@export var hp: float = 1500.0
@export var size: int = 15
## Rubble it throws when it crumbles.
@export var worth: float = 400.0
## Seconds between its boss climbing out and the den crumbling (the boss spawns only round a
## standing den).
@export var crumble_seconds: float = 1.5
@export_group("Den boss")
## The boss's HP as a share of its whole horde's HP.
@export_range(0.0, 2.0) var boss_share: float = 0.25
## Essence the boss spills when it dies, times the den's horde roll (bigger dens pay more).
@export var boss_essence: int = 5
## The boss's body size in px.
@export var boss_size: int = EnemyVariant.BOSS_BASE_SIZE
@export_group("Composition")
## Chances for each variant a den rolls (1 to 3 per den): an element, a bigger body (rolled
## again per pixel), Fast, Tough, Sapper (not flyers).
@export var element_chance: float = 0.5
@export var grow_chance: float = 0.3
@export var affix_chance: float = 0.25
## Kind weights: swarm, multipixel, digger, flyer.
@export var kind_weights: PackedFloat32Array = PackedFloat32Array([0.4, 0.3, 0.15, 0.15])

## The current wave (main sets it at each wave start): hordes wake at its level.
var wave: int = 1
var wave_hp_scale: float = 1.0
var wave_count: int = 20
## The wave rules (main hands them down): a horde brings only the kinds, elements, bodies and
## affixes its wave allows (user, 2026-12-17). Null: the recipe as rolled.
var waves: WaveDirector


class Den:
	var angle: float = 0.0
	var position: Vector2 = Vector2.INF
	var state: State = State.ASLEEP
	## Its kinds: one EnemyVariant per variant, count = its share in hundredths.
	var recipe: Array[EnemyVariant] = []
	## How much bigger or smaller than horde_waves its horde is.
	var horde_roll: float = 1.0
	## Still to pour out, per recipe variant.
	var left: Array[int] = []
	var group: int = -1
	var pouring_for: float = 0.0
	var carry: float = 0.0
	## How close noise has brought it to waking, 0 to 1 (see listen).
	var restless: float = 0.0
	## Whether den_stirring has been sent since it last calmed down.
	var stirring: bool = false
	## Set when it wakes: its horde's whole HP, and the wave level and HP scale it woke at.
	var horde_hp: float = 0.0
	var woke_level: int = 1
	var woke_scale: float = 1.0
	## Seconds until it crumbles, once empty.
	var crumble_in: float = 0.0


# Dens by index (0 to MAX_DENS - 1); destroyed ones are erased.
var _dens: Dictionary[int, Den] = {}
# Built buildings: GPU slot -> position (a den wakes when one comes near).
var _buildings: Dictionary[int, Vector2] = {}
# Horde groups: the den index pouring through each (-1 = free).
var _groups: Array[int] = [-1, -1, -1, -1]
# Dens woken while every group was busy, in order.
var _waiting: Array[int] = []
# Structure slots with a path to the core (GpuWorld.structures_open; -1 = not told, all open).
var _open: int = -1
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


## Which structures have a path to the core (a bit per structure slot; dens after the
## GpuWorld.NEST_SLOTS nests). A woken den sealed in its pocket holds its horde until the player
## opens the pocket (user, 2026-12-17).
func set_open(open: int) -> void:
	_open = open


## Whether den [param index] has a path to the core.
func is_open(index: int) -> bool:
	return _open & (1 << (GpuWorld.NEST_SLOTS + index)) != 0


## Starts a run's dens: between min_dens and max_dens of them, spread round the map, each with
## its own composition. Seeded so a run repeats.
func start(run_seed: int) -> void:
	_dens.clear()
	_waiting.clear()
	_groups = [-1, -1, -1, -1]
	_rng.seed = hash([run_seed, "dens"])
	var dens: int = mini(_rng.randi_range(mini(min_dens, max_dens), max_dens), MAX_DENS)
	var turn: float = _rng.randf() * TAU
	for index: int in dens:
		var den: Den = Den.new()
		den.angle = wrapf(turn + (index + _rng.randf_range(0.2, 0.8)) * TAU / dens, -PI, PI)
		den.recipe = roll_recipe(_rng)
		den.horde_roll = _rng.randf_range(1.0 - horde_spread, 1.0 + horde_spread)
		_dens[index] = den
		den_requested.emit(index, den.angle, hp, size, worth)


## A den's composition: 1 to 3 variants with random kinds, elements, sizes and affixes; each
## variant's count holds its share of the horde in hundredths.
func roll_recipe(rng: RandomNumberGenerator) -> Array[EnemyVariant]:
	var recipe: Array[EnemyVariant] = []
	var parts: int = rng.randi_range(1, GROUP_SIZE)
	var shares: Array[float] = []
	var total: float = 0.0
	for i: int in parts:
		shares.append(rng.randf_range(0.5, 1.5))
		total += shares[i]
	for i: int in parts:
		var variant: EnemyVariant = EnemyVariant.new(rng.rand_weighted(kind_weights))
		if rng.randf() < element_chance:
			variant.element = rng.randi_range(ElementCatalog.FIRE, ElementCatalog.count() - 1)
		while variant.size < EnemyVariant.MAX_SIZE and rng.randf() < grow_chance:
			variant.size += 1
		if rng.randf() < affix_chance:
			variant.affixes |= EnemyVariant.FAST
		if rng.randf() < affix_chance:
			variant.affixes |= EnemyVariant.TOUGH
		if variant.kind != EnemyCatalog.FLYER and rng.randf() < affix_chance:
			variant.affixes |= EnemyVariant.SAPPER
		variant.count = maxi(roundi(shares[i] / total * 100.0), 1)
		recipe.append(variant)
	return recipe


## The current wave: hordes woken from now on have its level and toughness, and a size based
## on its enemy count.
func set_wave(number: int, hp_scale: float, enemy_count: int) -> void:
	wave = number
	wave_hp_scale = hp_scale
	wave_count = enemy_count


## Dens on the map or on their way (not destroyed).
func count() -> int:
	return _dens.size()


func state_of(index: int) -> State:
	return _dens[index].state if _dens.has(index) else State.EMPTY


func position_of(index: int) -> Vector2:
	return _dens[index].position if _dens.has(index) else Vector2.INF


## The den whose body covers [param at] (world px, with [param pad] px to spare), or -1.
func den_at(at: Vector2, pad: float = 1.0) -> int:
	for index: int in _dens:
		if _dens[index].position.distance_to(at) <= size * 0.5 + pad:
			return index
	return -1


## The horde den [param index] would pour out if it woke now (its size is rolled at waking,
## from the wave it wakes in).
func expected_horde(index: int) -> int:
	if not _dens.has(index):
		return 0
	return maxi(roundi(horde_waves * wave_count * _dens[index].horde_roll), min_horde)


## Den [param index]'s kinds, e.g. "Frost Multipixel, Fast Swarm" (for the hover text).
func kinds_in(index: int) -> String:
	if not _dens.has(index):
		return ""
	var names: PackedStringArray = []
	for variant: EnemyVariant in recipe_now(index):
		if not names.has(variant.display_name()):
			names.append(variant.display_name())
	return ", ".join(names)


## Den [param index]'s recipe as it would pour out now: before waking, limited to what the
## current wave allows; once awake, its horde as it woke.
func recipe_now(index: int) -> Array[EnemyVariant]:
	var den: Den = _dens.get(index)
	if den == null:
		return []
	if waves == null or den.state != State.ASLEEP:
		return den.recipe
	var allowed: Array[EnemyVariant] = []
	for variant: EnemyVariant in den.recipe:
		allowed.append(waves.allowed_variant(variant, wave))
	return allowed


## Enemies den [param index] still holds.
func left_in(index: int) -> int:
	var total: int = 0
	if _dens.has(index):
		for amount: int in _dens[index].left:
			total += amount
	return total


## What the GPU says happened (GpuWorld.structures_reported): slots from FIRST_SLOT on are dens.
func report(destroyed: int, placed: Dictionary[int, Vector2]) -> void:
	for slot: int in placed:
		var index: int = slot - FIRST_SLOT
		if _dens.has(index):
			_dens[index].position = placed[slot]
			for building: int in _buildings:
				_check_wake(index, _buildings[building])
	for index: int in MAX_DENS:
		if destroyed & (1 << (FIRST_SLOT + index)) and _dens.has(index) and _dens[index].position != Vector2.INF:
			_destroy(index)


## Structures that took damage (GpuWorld.structures_hit, a bit per slot): a hit wakes a
## sleeping den, wherever the shot came from (user, 2026-12-16: a mortar can reach a den
## without anything built in its wake ring).
func on_hit(hit: int) -> void:
	for index: int in MAX_DENS:
		if hit & (1 << (FIRST_SLOT + index)) and _dens.has(index) and _dens[index].position != Vector2.INF:
			wake(index) # Does nothing unless it is asleep.


## Lets [param seconds] pass under [param noise]: each sleeping den's restlessness rises with the
## noise in its cell (fastest at noise_full, fill_seconds to fill), or falls when it is under
## noise_calm (calm_seconds to empty). Past stir_at it is stirring; full, it wakes.
func listen(noise: NoiseMap, seconds: float) -> void:
	if not hears_noise:
		return
	for index: int in _dens:
		var den: Den = _dens[index]
		if den.state != State.ASLEEP or den.position == Vector2.INF:
			continue
		var level: float = noise.level_at(den.position)
		den.restless = restless_after(den.restless, level, seconds)
		if den.restless >= stir_at and not den.stirring:
			den.stirring = true
			den_stirring.emit(index, den.position)
		elif den.restless < stir_at - 0.15:
			den.stirring = false # Calmed down: it warns again next time.
		if den.restless >= 1.0:
			wake(index)


## A den's restlessness [param restless] after [param seconds] of [param level] noise.
func restless_after(restless: float, level: float, seconds: float) -> float:
	if level < noise_calm:
		return maxf(restless - seconds / maxf(calm_seconds, 0.001), 0.0)
	var strength: float = clampf(level / maxf(noise_full, 0.001), 0.0, 1.0)
	return minf(restless + strength * seconds / maxf(fill_seconds, 0.001), 1.0)


## How close den [param index] is to waking from noise, 0 to 1 (0 once awake).
func restless_of(index: int) -> float:
	var den: Den = _dens.get(index)
	return den.restless if den != null and den.state == State.ASLEEP else 0.0


## Where the dens still asleep are (placed ones only).
func sleeping_dens() -> Array[Vector2]:
	var result: Array[Vector2] = []
	for index: int in _dens:
		if _dens[index].state == State.ASLEEP and _dens[index].position != Vector2.INF:
			result.append(_dens[index].position)
	return result


## Where the dens worth destroying are: placed and not yet an empty shell (asleep or awake;
## turrets don't target empty ones).
func standing_dens() -> Array[Vector2]:
	var result: Array[Vector2] = []
	for index: int in _dens:
		if _dens[index].state != State.EMPTY and _dens[index].position != Vector2.INF:
			result.append(_dens[index].position)
	return result


## A building was built at [param at] (Buildings.building_built): dens near it wake.
func on_building_built(slot: int, at: Vector2, _kind: int, _ammo: float = 0.0, _ore: float = 0.0, _xp: float = 0.0,
		_wear: float = 0.0) -> void:
	_buildings[slot] = at
	for index: int in _dens:
		_check_wake(index, at)


func on_building_removed(slot: int) -> void:
	_buildings.erase(slot)


func _check_wake(index: int, at: Vector2) -> void:
	var den: Den = _dens[index]
	if den.state == State.ASLEEP and den.position != Vector2.INF and den.position.distance_to(at) <= wake_radius:
		wake(index)


## Wakes den [param index]: its horde is sized and leveled by the current wave, and it starts
## pouring out as soon as a horde group is free.
func wake(index: int) -> void:
	var den: Den = _dens.get(index)
	if den == null or den.state != State.ASLEEP:
		return
	var horde: int = maxi(roundi(horde_waves * wave_count * den.horde_roll), min_horde)
	den.recipe = recipe_now(index) # It wakes once: from here on its horde is fixed.
	den.left.clear()
	for variant: EnemyVariant in den.recipe:
		# Tougher variants come in fewer (like waves), so a horde's HP follows its size.
		den.left.append(maxi(roundi(horde * variant.count / 100.0 / variant.hp_multiplier()), 1))
	den.horde_hp = 0.0
	for part: int in den.recipe.size():
		den.horde_hp += den.left[part] * den.recipe[part].max_hp(wave_hp_scale)
	den.woke_level = wave
	den.woke_scale = wave_hp_scale
	den.state = State.WAITING
	_waiting.append(index)
	den_woke.emit(index, den.position, left_in(index))
	den_state_changed.emit(index, hp, size, worth, true, false)
	_assign_groups()


func _assign_groups() -> void:
	for group: int in GROUPS:
		if _waiting.is_empty():
			return
		if _groups[group] >= 0:
			continue
		var index: int = _waiting.pop_front()
		var den: Den = _dens[index]
		_groups[group] = index
		den.group = group
		den.state = State.POURING
		den.pouring_for = 0.0
		den.carry = 0.0
		var variants: Array[EnemyVariant] = []
		for part: EnemyVariant in den.recipe:
			var variant: EnemyVariant = EnemyVariant.new(part.kind)
			variant.size = part.size
			variant.element = part.element
			variant.affixes = part.affixes
			variant.level = wave
			variants.append(variant)
		horde_loaded.emit(group, variants, wave_hp_scale, index)


## How many enemies a den pours out per second [param seconds] after it started.
func rate_at(seconds: float) -> float:
	var opened: float = clampf(seconds / maxf(ramp_seconds, 0.001), 0.0, 1.0)
	return lerpf(start_rate, max_rate, opened * opened)


func _physics_process(delta: float) -> void:
	var cost_start: int = Time.get_ticks_usec()
	advance(delta)
	FrameCosts.add(&"dens", cost_start)


## Pours [param delta] seconds' worth out of every den that is pouring, and crumbles empty dens
## whose boss is out.
func advance(delta: float) -> void:
	if delta <= 0.0:
		return
	for index: int in _dens:
		var crumbling: Den = _dens[index]
		if crumbling.state == State.EMPTY and crumbling.crumble_in > 0.0:
			crumbling.crumble_in -= delta
			if crumbling.crumble_in <= 0.0:
				# The GPU kills it next tick and reports it destroyed (report → _destroy).
				den_state_changed.emit(index, hp, size, worth, false, true)
	for group: int in GROUPS:
		var index: int = _groups[group]
		if index < 0:
			continue
		var den: Den = _dens[index]
		if not is_open(index):
			continue # Sealed in: the horde waits inside.
		den.pouring_for += delta
		den.carry += rate_at(den.pouring_for) * delta
		var due: int = int(den.carry)
		if due <= 0:
			continue
		den.carry -= due
		var counts: Array[int] = []
		counts.resize(den.left.size())
		counts.fill(0)
		# Mixed: each enemy comes from a variant picked by what is left of it.
		for n: int in due:
			var total: int = left_in(index)
			if total <= 0:
				break
			var pick: int = _rng.randi_range(0, total - 1)
			for part: int in den.left.size():
				if pick < den.left[part]:
					den.left[part] -= 1
					counts[part] += 1
					break
				pick -= den.left[part]
		horde_spawn_requested.emit(group, counts)
		if left_in(index) <= 0:
			_empty(index)


func _empty(index: int) -> void:
	var den: Den = _dens[index]
	_free_group(den)
	den.state = State.EMPTY
	boss_released.emit(index, boss_for(den), boss_scale(den))
	den.crumble_in = maxf(crumble_seconds, 0.001)


## [param den]'s boss: a big version of its main kind (the largest share of its horde), with
## that variant's element and affixes (no Sapper), at the level the den woke at, carrying
## boss_essence × its horde roll.
func boss_for(den: Den) -> EnemyVariant:
	var main: EnemyVariant = den.recipe[0]
	for part: EnemyVariant in den.recipe:
		if part.count > main.count:
			main = part
	var boss: EnemyVariant = EnemyVariant.new(main.kind, 1)
	boss.size = maxi(boss_size, main.size)
	boss.element = main.element
	boss.affixes = (main.affixes & ~EnemyVariant.SAPPER) | EnemyVariant.BOSS
	boss.level = den.woke_level
	boss.essence = maxi(roundi(boss_essence * den.horde_roll), 1)
	boss.from_den = true
	return boss


## The HP scale that gives [param den]'s boss boss_share of its horde's HP (at least the scale
## the den woke at).
func boss_scale(den: Den) -> float:
	var boss: EnemyVariant = boss_for(den)
	var plain: float = boss.max_hp(1.0)
	return maxf(boss_share * den.horde_hp / maxf(plain, 0.001), den.woke_scale)


func _free_group(den: Den) -> void:
	if den.group >= 0:
		_groups[den.group] = -1
		den.group = -1
	_assign_groups()


func _destroy(index: int) -> void:
	var den: Den = _dens[index]
	_dens.erase(index)
	_waiting.erase(index)
	_free_group(den)
	den_destroyed.emit(index, den.position)
