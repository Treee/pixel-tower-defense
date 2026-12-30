# DenDirector

`game/den_director.gd` · extends `Node`

Dens (user, 2026-12-15): dormant enemy buildings out in the land beyond the cocoon, each holding a sleeping horde of hundreds or thousands. A den wakes when it is hit or any building comes within wake_radius; then it pours its horde out at a rate that ramps up to max_rate and holds until it is empty. Its enemies are at the current wave's level, but each den has its own composition (rolled per den; at waking limited to what the wave allows, see waves). Den bosses (user, 2026-12-17): a den can't be hurt (the GPU ignores damage on it). Once its last enemy is out, its boss climbs out (boss_released: a big version of its main kind with boss_share of the horde's HP, carrying essence), and crumble_seconds later the den crumbles (the GPU kills it: rubble, no essence). The boss spills its essence where it dies.

The GPU owns the dens (reserved agents, structure slots after the nests; see GpuWorld.place_den) and spawns the hordes around them (GpuWorld.set_den_horde): this node decides when and how many, and hears where they went and when they died (`report()`).

## Signals

- `den_requested(index: int, angle: float, hp: float, size: int, worth: float)`: Asks the world to put den *index* on the map near *angle*, asleep.
- `den_state_changed(index: int, hp: float, size: int, worth: float, awake: bool, empty: bool)`: Den *index* changes its look: awake (pouring out), or empty (the GPU then destroys it, and `report()` hears of it).
- `horde_loaded(group: int, variants: Array[EnemyVariant], hp_scale: float, index: int)`: Horde group *group* now holds den *index*'s *variants* at *hp_scale*.
- `horde_spawn_requested(group: int, counts: Array[int])`: Spawn *counts* (one per variant of horde group *group*) around its den.
- `den_woke(index: int, at: Vector2, horde: int)`: Den *index* at *at* woke with a horde of *horde*.
- `den_stirring(index: int, at: Vector2)`: Sleeping den *index* at *at* grew restless past stir_at: noise will wake it soon.
- `den_destroyed(index: int, at: Vector2)`: Den *index* crumbled at *at* (gone from the map).
- `boss_released(index: int, boss: EnemyVariant, hp_scale: float)`: Den *index*'s horde is out: spawn *boss* (at *hp_scale*) around it, in the den's own boss slot.

## Properties

- `@export_range(0, 16) min_dens: int = 6`: Dens at the start of a run: a random count between these.
- `@export_range(0, 16) max_dens: int = 10`
- `@export horde_waves: float = 8.0`: A horde holds this many times the current wave's enemy count (each den rolls between 1 - horde_spread and 1 + horde_spread of it), at least min_horde.
- `@export_range(0.0, 0.9) horde_spread: float = 0.5`
- `@export min_horde: int = 150`
- `@export wake_radius: float = 40.0`: A building this close wakes a den (px, to its center).
- `@export noise_full: float = 20.0`: Noise (NoiseMap level in the den's cell) that fills a den's restlessness fastest; under noise_calm it calms down instead.
- `@export noise_calm: float = 1.0`
- `@export fill_seconds: float = 150.0`: Seconds of full noise that take a den from calm to awake, and of quiet that calm it fully.
- `@export calm_seconds: float = 240.0`
- `@export_range(0.0, 1.0) stir_at: float = 0.5`: Restlessness at which a den shows as stirring (an alert and its hover text).
- `hears_noise: bool = true`: Off, noise never wakes a den: only a hit or a building near it does (main's noise_on).
- `@export start_rate: float = 0.5`: Like a tap opening (user, 2026-12-15: "slow at first then eventually at maximum rate"): start_rate enemies per second when a den wakes, easing in (squared) to max_rate over ramp_seconds, then max_rate until empty. Was 2/s climbing 1.5/s every second to 30/s, which let most of a horde out in the first minute.
- `@export ramp_seconds: float = 90.0`
- `@export max_rate: float = 15.0`
- `@export hp: float = 1500.0`: The den body's HP record (it can't be hurt; the GPU only needs it alive).
- `@export size: int = 15`
- `@export worth: float = 400.0`: Rubble it throws when it crumbles.
- `@export crumble_seconds: float = 1.5`: Seconds between its boss climbing out and the den crumbling (the boss spawns only round a standing den).
- `@export_range(0.0, 2.0) boss_share: float = 0.25`: The boss's HP as a share of its whole horde's HP.
- `@export boss_essence: int = 5`: Essence the boss spills when it dies, times the den's horde roll (bigger dens pay more).
- `@export boss_size: int = EnemyVariant.BOSS_BASE_SIZE`: The boss's body size in px.
- `@export element_chance: float = 0.5`: Chances for each variant a den rolls (1 to 3 per den): an element, a bigger body (rolled again per pixel), Fast, Tough, Sapper (not flyers).
- `@export grow_chance: float = 0.3`
- `@export affix_chance: float = 0.25`
- `@export kind_weights: PackedFloat32Array = PackedFloat32Array([0.4, 0.3, 0.15, 0.15])`: Kind weights: swarm, multipixel, digger, flyer.
- `wave: int = 1`: The current wave (main sets it at each wave start): hordes wake at its level.
- `wave_hp_scale: float = 1.0`
- `wave_count: int = 20`
- `waves: WaveDirector`: The wave rules (main hands them down): a horde brings only the kinds, elements, bodies and affixes its wave allows (user, 2026-12-17). Null: the recipe as rolled.

## Constants

- `MAX_DENS: int = 16`: Most dens (GpuWorld.DEN_SLOTS); their structure slots start after the nests' (NEST_SLOTS).
- `GROUPS: int = 4`: Hordes pouring out at once, and variants per horde (GpuWorld.DEN_GROUPS, DEN_GROUP_SIZE): a den that wakes while all groups are busy waits its turn.

Also: `FIRST_SLOT: int = 8`, `GROUP_SIZE: int = 3`

## Enums

- `State { ASLEEP, WAITING, POURING, EMPTY }`: EMPTY: its horde and boss are out; it crumbles soon.

## Methods

- `set_open(open: int) -> void`: Which structures have a path to the core (a bit per structure slot; dens after the GpuWorld.NEST_SLOTS nests). A woken den sealed in its pocket holds its horde until the player opens the pocket (user, 2026-12-17).
- `is_open(index: int) -> bool`: Whether den *index* has a path to the core.
- `start(run_seed: int) -> void`: Starts a run's dens: between min_dens and max_dens of them, spread round the map, each with its own composition. Seeded so a run repeats.
- `roll_recipe(rng: RandomNumberGenerator) -> Array[EnemyVariant]`: A den's composition: 1 to 3 variants with random kinds, elements, sizes and affixes; each variant's count holds its share of the horde in hundredths.
- `set_wave(number: int, hp_scale: float, enemy_count: int) -> void`: The current wave: hordes woken from now on have its level and toughness, and a size based on its enemy count.
- `count() -> int`: Dens on the map or on their way (not destroyed).
- `state_of(index: int) -> State`
- `position_of(index: int) -> Vector2`
- `den_at(at: Vector2, pad: float = 1.0) -> int`: The den whose body covers *at* (world px, with *pad* px to spare), or -1.
- `expected_horde(index: int) -> int`: The horde den *index* would pour out if it woke now (its size is rolled at waking, from the wave it wakes in).
- `kinds_in(index: int) -> String`: Den *index*'s kinds, e.g. "Frost Multipixel, Fast Swarm" (for the hover text).
- `recipe_now(index: int) -> Array[EnemyVariant]`: Den *index*'s recipe as it would pour out now: before waking, limited to what the current wave allows; once awake, its horde as it woke.
- `left_in(index: int) -> int`: Enemies den *index* still holds.
- `report(destroyed: int, placed: Dictionary[int, Vector2]) -> void`: What the GPU says happened (GpuWorld.structures_reported): slots from FIRST_SLOT on are dens.
- `on_hit(hit: int) -> void`: Structures that took damage (GpuWorld.structures_hit, a bit per slot): a hit wakes a sleeping den, wherever the shot came from (user, 2026-12-16: a mortar can reach a den without anything built in its wake ring).
- `listen(noise: NoiseMap, seconds: float) -> void`: Lets *seconds* pass under *noise*: each sleeping den's restlessness rises with the noise in its cell (fastest at noise_full, fill_seconds to fill), or falls when it is under noise_calm (calm_seconds to empty). Past stir_at it is stirring; full, it wakes.
- `restless_after(restless: float, level: float, seconds: float) -> float`: A den's restlessness *restless* after *seconds* of *level* noise.
- `restless_of(index: int) -> float`: How close den *index* is to waking from noise, 0 to 1 (0 once awake).
- `sleeping_dens() -> Array[Vector2]`: Where the dens still asleep are (placed ones only).
- `standing_dens() -> Array[Vector2]`: Where the dens worth destroying are: placed and not yet an empty shell (asleep or awake; turrets don't target empty ones).
- `on_building_built(slot: int, at: Vector2, _kind: int, _ammo: float = 0.0, _ore: float = 0.0, _xp: float = 0.0, _wear: float = 0.0) -> void`: A building was built at *at* (Buildings.building_built): dens near it wake.
- `on_building_removed(slot: int) -> void`
- `wake(index: int) -> void`: Wakes den *index*: its horde is sized and leveled by the current wave, and it starts pouring out as soon as a horde group is free.
- `rate_at(seconds: float) -> float`: How many enemies a den pours out per second *seconds* after it started.
- `advance(delta: float) -> void`: Pours *delta* seconds' worth out of every den that is pouring, and crumbles empty dens whose boss is out.
- `boss_for(den: Den) -> EnemyVariant`: *den*'s boss: a big version of its main kind (the largest share of its horde), with that variant's element and affixes (no Sapper), at the level the den woke at, carrying boss_essence × its horde roll.
- `boss_scale(den: Den) -> float`: The HP scale that gives *den*'s boss boss_share of its horde's HP (at least the scale the den woke at).

## Private methods

`_check_wake`, `_assign_groups`, `_physics_process`, `_empty`, `_free_group`, `_destroy`

## class Den

### Properties

- `angle: float = 0.0`
- `position: Vector2 = Vector2.INF`
- `state: State = State.ASLEEP`
- `recipe: Array[EnemyVariant] = []`: Its kinds: one EnemyVariant per variant, count = its share in hundredths.
- `horde_roll: float = 1.0`: How much bigger or smaller than horde_waves its horde is.
- `left: Array[int] = []`: Still to pour out, per recipe variant.
- `group: int = -1`
- `pouring_for: float = 0.0`
- `carry: float = 0.0`
- `restless: float = 0.0`: How close noise has brought it to waking, 0 to 1 (see listen).
- `stirring: bool = false`: Whether den_stirring has been sent since it last calmed down.
- `horde_hp: float = 0.0`: Set when it wakes: its horde's whole HP, and the wave level and HP scale it woke at.
- `woke_level: int = 1`
- `woke_scale: float = 1.0`
- `crumble_in: float = 0.0`: Seconds until it crumbles, once empty.

## In scenes and resources

- `game/main.tscn` node `DenDirector` (Node)

## Uses

[ElementCatalog](ElementCatalog.md), [EnemyCatalog](EnemyCatalog.md), [EnemyVariant](EnemyVariant.md), [FrameCosts](FrameCosts.md), [GpuWorld](GpuWorld.md), [NoiseMap](NoiseMap.md), [WaveDirector](WaveDirector.md)

## Used by

[Main](Main.md), [ScaleBase](ScaleBase.md), [WorldText](WorldText.md)

## Tested by

[bench_bot_scenarios](bench_bot_scenarios.md), [ScenarioTest](ScenarioTest.md), [test_dens](test_dens.md), [test_horde_scenarios](test_horde_scenarios.md), [test_noise](test_noise.md), [test_surface_scenarios](test_surface_scenarios.md), [test_world_probe](test_world_probe.md)
