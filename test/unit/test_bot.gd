extends GutTest
## The bot player (user, 2026-12-15): fronts from the activity map, and what it builds and buys
## on a small made-up map (a hollow with one tunnel going east).

const SIZE: int = 128
const CORE_AT: Vector2 = Vector2(64, 64)
const HOLLOW: float = 30.0

var state: RunState
var buildings: Buildings
var bot: BotPlayer
var actions: PlayerActions
var activity: ActivityMap
var drops: ActivityMap


func before_each() -> void:
	state = autofree(RunState.new())
	state.reset()
	buildings = autofree(Buildings.new())
	buildings.setup(state, CORE_AT, 4.0)
	bot = BotPlayer.new()
	add_child_autofree(bot)
	bot.set_physics_process(false)
	actions = autofree(PlayerActions.new())
	actions.setup(state, buildings, SIZE)
	bot.setup(state, buildings, actions, CORE_AT, SIZE, HOLLOW)
	bot.use_profile(0)  # the behaviour tests are tuned to Balanced
	bot.profile = bot.profile.duplicate()
	bot.profile.air_from_wave = 1000  # no home ring: these tests are about fronts (the ring test turns it on)
	bot.backlog_seconds = INF  # nothing gets built here (Buildings isn't ticking)
	activity = ActivityMap.new(SIZE, 8.0)
	bot.activity = activity
	drops = ActivityMap.new(SIZE, 8.0)
	bot.drops = drops


func after_each() -> void:
	BotPlayer.chosen_profile = BotPlayer.DEFAULT_PROFILE  # use_profile sets the static choice


# Fighting at the east tunnel's mouth (two cells, so the hot spot sits on the tunnel's axis).
func _fight_east(heat: float = 100.0) -> void:
	activity.add(Vector2(CORE_AT.x + HOLLOW + 6.0, CORE_AT.y - 4.0), heat)
	activity.add(Vector2(CORE_AT.x + HOLLOW + 6.0, CORE_AT.y + 4.0), heat)


# Rubble lying just past the east tunnel's mouth, out of the core's pickup.
func _drops_east(units: float = 60.0) -> void:
	drops.add(Vector2(CORE_AT.x + HOLLOW + 8.0, CORE_AT.y - 4.0), units)
	drops.add(Vector2(CORE_AT.x + HOLLOW + 8.0, CORE_AT.y + 4.0), units)


# A fog picture: the hollow in sight, plus a tunnel [param width] px wide going out in
# direction [param angle] (none when width is 0).
static func _picture(angle: float = 0.0, width: float = 10.0) -> PackedByteArray:
	var vis: PackedByteArray = PackedByteArray()
	vis.resize(SIZE * SIZE * 4)
	var dir: Vector2 = Vector2.from_angle(angle)
	for y: int in SIZE:
		for x: int in SIZE:
			var offset: Vector2 = Vector2(x + 0.5, y + 0.5) - CORE_AT
			var along: float = offset.dot(dir)
			var across: float = absf(offset.cross(dir))
			if offset.length() <= HOLLOW + 1.0 or (width > 0.0 and along > 0.0 and along < HOLLOW + 14.0 and across <= width * 0.5):
				vis[(y * SIZE + x) * 4] = 1
	return vis


func test_with_no_fighting_yet_it_rings_the_core_with_guns() -> void:
	bot.set_visibility(_picture(0.0))
	bot.set_wave(1)
	for i: int in 8:
		bot.think()
	assert_eq(bot.fronts.size(), 0)
	var east: int = 0
	var west: int = 0
	var guns: int = 0
	for slot: int in buildings.layout.slots():
		var at: Vector2 = buildings.layout.position_of(slot)
		# Once the ring stands it starts mining while it waits (a miner and its relays).
		if bot._miners().has(slot) or buildings.layout.kind_of(slot) == BuildingCatalog.TRANSMITTER:
			continue
		assert_eq(buildings.layout.kind_of(slot), BuildingCatalog.GUN)
		assert_lte(at.distance_to(CORE_AT), bot.opening_ring + 8.0, "round the core")
		guns += 1
		east += 1 if at.x > CORE_AT.x + 4.0 else 0
		west += 1 if at.x < CORE_AT.x - 4.0 else 0
	assert_eq(guns, bot.opening_guns)
	assert_true(east > 0 and west > 0, "spread round it")


func test_the_hottest_fighting_becomes_its_front() -> void:
	_fight_east()
	bot.set_visibility(_picture(0.0))
	bot.think()
	assert_eq(bot.fronts.size(), 1)
	assert_lt(bot.fronts[0].distance_to(CORE_AT + Vector2(HOLLOW + 6.0, 0)), 6.0)
	# The fight moves north and the east cools down: the front follows.
	activity.fade(activity.half_life * 4.0)
	activity.add(CORE_AT + Vector2(0, -20), 200.0)
	bot.think()
	assert_eq(bot.fronts.size(), 1)
	assert_lt(bot.fronts[0].y, CORE_AT.y - 10.0)


func test_it_chains_transmitters_then_packs_turrets_at_the_mouth() -> void:
	_fight_east()
	bot.set_visibility(_picture(0.0))
	bot.set_wave(1)
	for i: int in 12:
		bot.think()
	var transmitters: int = 0
	var turrets: Array[Vector2] = []
	for slot: int in buildings.layout.slots():
		var at: Vector2 = buildings.layout.position_of(slot)
		if bot._miners().has(slot):
			continue # Its first miner goes in early, wherever the rock is.
		if buildings.layout.kind_of(slot) == BuildingCatalog.GUN:
			assert_true(at.x > CORE_AT.x, "turrets toward the east front")
		assert_true(buildings.network.is_planned_linked(slot), "every building will be connected")
		match buildings.layout.kind_of(slot):
			BuildingCatalog.TRANSMITTER:
				if at.x > CORE_AT.x:
					transmitters += 1
			BuildingCatalog.GUN:
				turrets.append(at)
	assert_gt(transmitters, 0)
	assert_gt(turrets.size(), 4)
	assert_true(turrets[0].x >= turrets[turrets.size() - 1].x, "the first turret is nearest the mouth")


func test_a_drifting_front_reuses_the_transmitters_already_standing() -> void:
	_fight_east()
	bot.set_visibility(_picture(0.0))
	bot.set_wave(1)
	for i: int in 12:
		bot.think()
	var before: int = _count_kind(BuildingCatalog.TRANSMITTER)
	# The fighting shifts a few pixels along the mouth, again and again.
	for shift: float in [-6.0, 6.0, -3.0, 4.0]:
		activity.fade(activity.half_life * 4.0)
		activity.add(Vector2(CORE_AT.x + HOLLOW + 6.0, CORE_AT.y + shift), 200.0)
		for i: int in 6:
			bot.think()
	assert_eq(_count_kind(BuildingCatalog.TRANSMITTER), before, "no new relays for a front that only drifts")


func test_it_waits_for_construction_and_saves_for_a_generator() -> void:
	_fight_east()
	bot.set_visibility(_picture(0.0))
	bot.set_wave(1)
	bot.backlog_seconds = 20.0
	buildings.core_power_rate = 3.0  # The rate this test was written for (default 10).
	for i: int in 30:
		bot.think()
	assert_lte(buildings.backlog(), buildings.power_rate() * 20.0 + 40.0, "stops placing once the queue is long")
	# Swamped and short of rubble for a generator: it saves rather than placing more blueprints.
	state.spend(state.amount_of(ResourceCatalog.RUBBLE), ResourceCatalog.RUBBLE, "test")
	state.add(ResourceCatalog.RUBBLE, 20, "test")
	var placed: int = buildings.layout.slots().size()
	assert_string_contains(bot.think(), "Waiting for construction")
	assert_eq(buildings.layout.slots().size(), placed, "nothing new while the queue is long")
	bot.profile = bot.profile.duplicate()
	bot.profile.generators_per_turret = 10.0  # wants more generators than it has
	# A long queue with the pool full is held by build rate; with the pool short, by power.
	var capacity: int = state.capacity_of(ResourceCatalog.POWER)
	state.spend(state.amount_of(ResourceCatalog.POWER) - roundi(capacity * 0.4), ResourceCatalog.POWER)
	assert_string_contains(bot.think(), "Saving")
	assert_eq(buildings.layout.slots().size(), placed, "nothing new while saving")
	assert_eq(state.amount_of(ResourceCatalog.RUBBLE), 20, "and no rubble spent on upgrades")


# Power grid (2026-12-23): every generator feeds the one pool, so turrets starved with the pool
# full are held by refill or reach, and only a pool running low earns a generator.
func test_starved_turrets_get_a_generator_only_when_the_pool_runs_low() -> void:
	_fight_east()
	bot.set_visibility(_picture(0.0))
	bot.set_wave(1)
	var guns: Array[int] = []
	for i: int in 6:
		guns.append(buildings.place(CORE_AT + Vector2(10.0, -15.0 + 6.0 * i), BuildingCatalog.GUN))
	state.add(ResourceCatalog.RUBBLE, 500, "test")
	assert_eq(state.amount_of(ResourceCatalog.POWER), state.capacity_of(ResourceCatalog.POWER), "the pool is full")
	# Half the guns have been empty for 10 s.
	for slot: int in guns.slice(0, 3):
		buildings._ammo_since[slot] = buildings._clock - 10.0
	assert_eq(buildings.ammo_waiting(bot.starved_seconds), 3)
	assert_false(bot.think().contains("Generator"), "no generator for a full pool")
	assert_eq(_count_kind(BuildingCatalog.GENERATOR), 0, "full pool: no generator")
	var capacity: int = state.capacity_of(ResourceCatalog.POWER)
	state.spend(state.amount_of(ResourceCatalog.POWER) - roundi(capacity * 0.4), ResourceCatalog.POWER)
	assert_string_contains(bot.think(), "short of ammo")
	assert_eq(_count_kind(BuildingCatalog.GENERATOR), 1, "pool at 40%: a generator")


func test_generators_stay_behind_the_core() -> void:
	_fight_east()
	bot.set_visibility(_picture(0.0))
	bot.set_wave(1)
	state.add(ResourceCatalog.RUBBLE, 2000, "test")
	state.spend(state.amount_of(ResourceCatalog.POWER), ResourceCatalog.POWER)
	for i: int in 12:
		bot.think()
	var generators: Array[int] = _think_and_list(0, BuildingCatalog.GENERATOR)
	assert_gt(generators.size(), 0, "an empty pool gets generators")
	for slot: int in generators:
		assert_lt(buildings.layout.position_of(slot).x, CORE_AT.x, "away from the east front")


func test_a_blueprint_waiting_with_power_gets_a_transmitter_by_it() -> void:
	_fight_east()
	bot.set_visibility(_picture(0.0))
	bot.set_wave(1)
	state.add(ResourceCatalog.RUBBLE, 500, "test")
	var rail: int = buildings.place(CORE_AT + Vector2(20.0, 0.0), BuildingCatalog.RAIL)
	assert_eq(buildings.longest_waiting(bot.build_wait_seconds), BuildingLayout.NO_BUILDING, "not waited long yet")
	buildings._build_since[rail] = buildings._clock - bot.build_wait_seconds - 1.0
	assert_eq(buildings.longest_waiting(bot.build_wait_seconds), rail)
	assert_string_contains(bot.think(), "build faster")
	var near: int = 0
	for slot: int in _think_and_list(0, BuildingCatalog.TRANSMITTER):
		near += 1 if buildings.layout.position_of(slot).distance_to(CORE_AT + Vector2(20.0, 0.0)) \
			< buildings.network.link_range else 0
	assert_eq(near, 1, "one transmitter beside the waiting rail")


func test_supply_grows_with_the_turrets_before_any_go_empty() -> void:
	_fight_east()
	bot.set_visibility(_picture(0.0))
	bot.set_wave(1)
	var wanted: int = ceili(buildings.power_rate() / bot.power_per_turret) + 1
	for i: int in wanted:
		buildings.place(CORE_AT + Vector2(-20.0 + 6.0 * (i % 7), -20.0 + 6.0 * floori(i / 7.0)), BuildingCatalog.GUN)
	state.add(ResourceCatalog.RUBBLE, 500, "test")
	assert_eq(buildings.ammo_waiting(0.0), 0, "nobody is waiting for ammo")
	assert_string_contains(bot.think(), "Generator")


func test_a_spare_transmitter_moves_instead_of_a_new_one() -> void:
	var spare: int = buildings.place(CORE_AT + Vector2(-14, 0), BuildingCatalog.TRANSMITTER)
	_fight_east()
	bot.set_visibility(_picture(0.0))
	bot.set_wave(1)
	bot.think()
	assert_eq(_count_kind(BuildingCatalog.TRANSMITTER), 1, "no new relay bought")
	assert_gt(buildings.layout.position_of(spare).x, CORE_AT.x, "the idle one moved east to the front")


func test_transmitters_reach_the_drops_without_piling_up() -> void:
	_fight_east()
	_drops_east()
	bot.set_visibility(_picture(0.0, 24.0))
	bot.set_wave(1)
	var relays: Array[int] = _think_and_list(60, BuildingCatalog.TRANSMITTER)
	assert_true(_picked_up(CORE_AT + Vector2(HOLLOW + 8.0, 0)), "a transmitter reaches the piles")
	assert_lte(relays.size(), 4, "one patch of piles: a few relays, not one per pile")


func test_with_terrain_it_builds_into_fog_but_not_onto_rock() -> void:
	# Nothing in sight past the hollow, but the terrain says the east is open and the west rock.
	var terrain: PackedByteArray = PackedByteArray()
	terrain.resize(SIZE * SIZE * 4)
	for y: int in SIZE:
		for x: int in SIZE:
			if x < CORE_AT.x - HOLLOW:
				terrain[(y * SIZE + x) * 4] = PixelMaterial.STONE
	bot.set_masks(WorldMasks.from_terrain(terrain, SIZE))
	bot.set_visibility(_picture(0.0, 0.0)) # Only the hollow in sight.
	var fog: Vector2 = CORE_AT + Vector2(HOLLOW + 10.0, 0)
	assert_true(bot._open_ground(fog), "fog over open ground is fine")
	assert_false(bot._open_ground(CORE_AT - Vector2(HOLLOW + 10.0, 0)), "rock is not, seen or not")


func test_it_builds_nothing_that_would_wake_a_den() -> void:
	var den: Vector2 = CORE_AT + Vector2(HOLLOW + 12.0, 0)
	bot.set_dens([den], 20.0)
	_fight_east()
	bot.set_visibility(_picture(0.0, 24.0))
	bot.set_wave(3)
	for slot: int in _think_and_list(40, BuildingCatalog.GUN) + _think_and_list(0, BuildingCatalog.TRANSMITTER):
		assert_gt(buildings.layout.position_of(slot).distance_to(den), 20.0 + bot.den_margin,
			"out of the den's wake radius")


func test_a_far_off_pile_does_not_block_the_near_ones() -> void:
	_fight_east()
	_drops_east(60.0)
	drops.add(Vector2(4, 4), 5000.0) # The richest pile, in a corner far off the network.
	bot.set_visibility(_picture(0.0, 24.0))
	bot.set_wave(1)
	_think_and_list(60, BuildingCatalog.TRANSMITTER)
	assert_true(_picked_up(CORE_AT + Vector2(HOLLOW + 8.0, 0)), "the reachable piles get a transmitter")


func test_shut_down_sends_nothing() -> void:
	var gun: int = buildings.buy(CORE_AT + Vector2(10, 0), BuildingCatalog.GUN)
	var power: int = state.amount_of(ResourceCatalog.POWER)
	buildings.shut_down()
	for i: int in 3:
		buildings._process(5.0)
	assert_false(buildings.layout.is_built(gun), "the core fell: no build power goes out")
	assert_eq(state.amount_of(ResourceCatalog.POWER), power)


func _count_kind(kind: int) -> int:
	var count: int = 0
	for slot: int in buildings.layout.slots():
		count += 1 if buildings.layout.kind_of(slot) == kind else 0
	return count


func test_a_transmitter_goes_to_the_drops_once_turrets_stand() -> void:
	_fight_east()
	_drops_east()
	bot.set_visibility(_picture(0.0))
	bot.set_wave(4)
	for i: int in 4: # Turrets already standing in the hollow, the mouth still free.
		buildings.buy(CORE_AT + Vector2(-10, -12 + i * 8), BuildingCatalog.GUN)
	for i: int in 8:
		bot.think()
	assert_true(_picked_up(CORE_AT + Vector2(HOLLOW + 8.0, 0)), "the piles past the mouth get covered")


func test_it_spends_ore_on_unlocks_first() -> void:
	bot.set_visibility(_picture(0.0))
	state.add(ResourceCatalog.ORE, 200)
	bot.think()
	assert_true(state.is_unlocked(BuildingCatalog.RAIL))


func test_it_waits_without_sight() -> void:
	assert_eq(bot.think(), "")
	assert_eq(buildings.layout.slots().size(), 0)


# Whether a built or planned transmitter (or the core) is within link range of [param at]: its
# piles are picked up.
func _picked_up(at: Vector2) -> bool:
	return buildings.network.position_of(buildings.network.nearest_planned_relay(at)).distance_to(at) \
		<= buildings.network.link_range


# Runs [param thinks] decisions with plenty of rubble and returns the slots of [param kind].
func _think_and_list(thinks: int, kind: int) -> Array[int]:
	state.add(ResourceCatalog.RUBBLE, 5000)
	for i: int in thinks:
		bot.think()
	var list: Array[int] = []
	for slot: int in buildings.layout.slots():
		if buildings.layout.kind_of(slot) == kind:
			list.append(slot)
	return list


func test_it_mines_the_rim_for_ore_away_from_the_front() -> void:
	_fight_east()
	bot.set_visibility(_picture(0.0))
	bot.set_wave(2)
	watch_signals(actions)
	_think_and_list(40, BuildingCatalog.GUN)
	var miners: Array[int] = bot._miners()
	for slot: int in miners:
		var at: Vector2 = buildings.layout.position_of(slot)
		assert_true(BuildingCatalog.is_turret(buildings.layout.kind_of(slot)), "miners are turrets")
		assert_lt(at.x, CORE_AT.x + 5.0, "a miner sits away from the east front")
		assert_gt(at.distance_to(CORE_AT), HOLLOW - 10.0, "against the rim")
		assert_true(buildings.network.is_planned_linked(slot), "and connected")
	assert_gt(miners.size(), 0, "at least one miner")
	assert_signal_emitted(actions, "stone_marked", "rock marked ahead of it to dig")
	var cells: Rect2i = get_signal_parameters(actions, "stone_marked")[0]
	assert_gt(Vector2(cells.get_center()).distance_to(CORE_AT), HOLLOW - 4.0, "the marked square lies at the rim, past the miner")


func test_off_the_cave_map_a_miner_goes_to_the_nearest_rock() -> void:
	# Open ground all round (no rim to cut), one patch of stone south-west of the core.
	var rock: Rect2i = Rect2i(16, 76, 16, 16)
	var terrain: PackedByteArray = PackedByteArray()
	terrain.resize(SIZE * SIZE * 4)
	for y: int in range(rock.position.y, rock.end.y):
		for x: int in range(rock.position.x, rock.end.x):
			terrain[(y * SIZE + x) * 4] = PixelMaterial.STONE
	bot.set_masks(WorldMasks.from_terrain(terrain, SIZE))
	_fight_east()
	var sight: PackedByteArray = _picture(0.0, 0.0)
	for y: int in range(CORE_AT.y, SIZE): # The south-west in sight too: building needs it.
		for x: int in int(CORE_AT.x):
			sight[(y * SIZE + x) * 4] = 1
	bot.set_visibility(sight)
	bot.set_wave(2)
	watch_signals(actions)
	_think_and_list(60, BuildingCatalog.GUN)
	var miners: Array[int] = bot._miners()
	assert_gt(miners.size(), 0, "at least one miner")
	var marked: Rect2i = get_signal_parameters(actions, "stone_marked")[0]
	assert_true(marked.intersects(rock), "the marked square is on the rock")
	for slot: int in miners:
		var at: Vector2 = buildings.layout.position_of(slot)
		assert_lt(at.distance_to(Vector2(marked.get_center())), BuildingCatalog.RANGES[buildings.layout.kind_of(slot)],
			"the miner stands in range of its rock")
		assert_true(buildings.network.is_planned_linked(slot), "and connected")


func test_a_short_bot_builds_its_first_miner_before_more_front_turrets() -> void:
	var terrain: PackedByteArray = PackedByteArray()
	terrain.resize(SIZE * SIZE * 4)
	for y: int in range(20, 36):
		for x: int in range(56, 72):
			terrain[(y * SIZE + x) * 4] = PixelMaterial.STONE
	bot.set_masks(WorldMasks.from_terrain(terrain, SIZE))
	_fight_east()
	bot.set_visibility(_picture(0.0, 0.0))
	bot.set_wave(6) # The front wants far more turrets than it has.
	for i: int in bot.opening_guns:
		buildings.place(CORE_AT + Vector2(HOLLOW - 6.0, -9.0 + 6.0 * i), BuildingCatalog.GUN)
	state.add(ResourceCatalog.RUBBLE, 400)
	for i: int in 20:
		bot.think()
	assert_gt(bot._miners().size(), 0, "a miner even though the front is short")


func test_it_rings_the_core_on_every_side_against_diggers_and_flyers() -> void:
	_fight_east()
	bot.set_visibility(_picture(0.0))
	bot.set_nests({0: CORE_AT + Vector2(0, -60)})
	bot.profile.air_from_wave = BotPlayer.PROFILES[0].air_from_wave
	bot.set_wave(8)
	var near_core: int = 0
	var sides: Dictionary[String, int] = {"north": 0, "south": 0, "east": 0, "west": 0}
	for slot: int in _think_and_list(60, BuildingCatalog.GUN):
		var at: Vector2 = buildings.layout.position_of(slot)
		if at.distance_to(CORE_AT) <= bot.air_radius + 8.0:
			near_core += 1
			var offset: Vector2 = at - CORE_AT
			if absf(offset.y) >= absf(offset.x):
				sides["north" if offset.y < 0.0 else "south"] += 1
			else:
				sides["west" if offset.x < 0.0 else "east"] += 1
	assert_gte(near_core, bot.profile.air_base, "a ring round the core")
	for side: String in sides:
		assert_gt(sides[side], 0, "guarded on the %s side (%s)" % [side, sides])


func test_an_expedition_heads_out_the_tunnel_toward_the_nest() -> void:
	# The tunnel goes east; the nest is out east and a bit south.
	var vis: PackedByteArray = _picture(0.0, 16.0)
	# Open land past the tunnel's end.
	for y: int in SIZE:
		for x: int in range(int(CORE_AT.x + HOLLOW + 12.0), SIZE):
			vis[(y * SIZE + x) * 4] = 1
	_fight_east()
	bot.set_visibility(vis)
	var nest: Vector2 = Vector2(122, 90)
	bot.set_nests({0: nest})
	bot.set_wave(4)
	var furthest: float = 0.0
	var outside: int = 0
	for slot: int in _think_and_list(80, BuildingCatalog.TRANSMITTER):
		var at: Vector2 = buildings.layout.position_of(slot)
		assert_true(buildings.network.is_planned_linked(slot), "the chain stays connected")
		furthest = maxf(furthest, at.x)
		if at.distance_to(CORE_AT) > HOLLOW + 4.0:
			outside += 1
	assert_gt(furthest, CORE_AT.x + HOLLOW + 4.0, "the chain left the hollow through the tunnel")
	# Whole hops, not a clump of relays (2026-12-15: one run laid ~15 in a few px).
	var hop: float = bot.relay_step * bot.min_hop
	assert_lte(outside, ceili(nest.distance_to(CORE_AT) / hop) + 1, "about one relay per hop out")


func test_a_full_front_lines_the_tunnel_walls_and_keeps_the_middle_open() -> void:
	_fight_east()
	bot.set_visibility(_picture(0.0, 36.0))
	bot.set_wave(12)
	var past_rim: int = 0
	for slot: int in _think_and_list(120, BuildingCatalog.GUN) + _think_and_list(0, BuildingCatalog.RAIL):
		var at: Vector2 = buildings.layout.position_of(slot)
		if at.x > CORE_AT.x + HOLLOW:
			past_rim += 1
			if at.distance_to(CORE_AT) <= HOLLOW + 4.0 + bot.relay_step:
				assert_gte(absf(at.y - CORE_AT.y), bot.open_lane * 0.5, "the lane down the middle stays open")
	assert_gt(past_rim, 0, "turrets line the tunnel once the space inside the rim is used")


func test_the_expedition_never_grows_from_a_miners_pocket() -> void:
	bot.set_visibility(_picture(0.0, 16.0))
	bot.fronts = [CORE_AT + Vector2(HOLLOW, 0)] as Array[Vector2]
	# A miner cutting south, with a relay out in its pocket right next to the nest's direction.
	var miner: int = buildings.place(CORE_AT + Vector2(0, HOLLOW - 4.0), BuildingCatalog.GUN)
	bot._miner_since[miner] = 0.0
	var pocket: Vector2 = CORE_AT + Vector2(0, HOLLOW + 10.0)
	buildings.place(pocket, BuildingCatalog.TRANSMITTER)
	var tunnel: Vector2 = CORE_AT + Vector2(HOLLOW + 8.0, 0)
	buildings.place(tunnel, BuildingCatalog.TRANSMITTER)
	var nest: Vector2 = CORE_AT + Vector2(10, 60)
	assert_eq(bot._expedition_tip(nest), tunnel, "the tunnel relay, not the pocket one nearer the nest")


func test_profiles_change_how_it_plays() -> void:
	assert_eq(BotPlayer.profile_names().size(), BotPlayer.PROFILES.size())
	assert_eq(BotPlayer.PROFILES[BotPlayer.DEFAULT_PROFILE].display_name, "Greedy economy", "Greedy economy by default (user)")
	bot.use_profile(2)
	assert_eq(bot.profile.display_name, "Greedy economy")
	assert_gt(bot.profile.max_miners, BotPlayer.PROFILES[0].max_miners, "greedy mines more")
	bot.use_profile(1)
	assert_lt(bot.profile.expedition_from_wave, BotPlayer.PROFILES[0].expedition_from_wave, "the expander leaves earlier")
	bot.use_profile(BotPlayer.DEFAULT_PROFILE)


func test_it_buys_storage_near_the_cap_and_any_track_once_its_lists_run_out() -> void:
	bot.set_visibility(_picture(0.0))
	state.add(ResourceCatalog.RUBBLE, state.capacity_of(ResourceCatalog.RUBBLE))
	bot.think()
	assert_eq(state.upgrade_level(UpgradeCatalog.RUBBLE_STORAGE), 1, "rubble at its cap: more storage first")
	# Any ore track counts, not only the plan's: the cheapest one it can buy now is picked.
	state.add(ResourceCatalog.ORE, 100)
	state.buy_upgrade(UpgradeCatalog.unlock_track(BuildingCatalog.PULSE))
	var cheapest: int = bot._cheapest_upgrade(ResourceCatalog.ORE, 0)
	assert_gte(cheapest, 0)
	assert_false(UpgradeCatalog.is_storage(cheapest))
	for track: int in UpgradeCatalog.count():
		if UpgradeCatalog.currency(track) == ResourceCatalog.ORE and state.can_buy_upgrade(track) \
				and not UpgradeCatalog.is_storage(track):
			assert_lte(state.upgrade_cost(cheapest), state.upgrade_cost(track))


func test_a_search_with_no_room_is_remembered_until_ground_comes_free() -> void:
	bot.set_visibility(_picture(0.0))
	var at: Vector2 = (CORE_AT + Vector2(-16, 0)).floor() + Vector2(0.5, 0.5)
	var slot: int = buildings.place(at, BuildingCatalog.GUN)
	assert_eq(bot._find_spot(at, 1.0, at), Vector2.INF, "taken")
	assert_eq(bot._no_room.size(), 1, "remembered")
	assert_eq(bot._find_spot(at, 1.0, at), Vector2.INF, "and not searched again")
	buildings.sell(slot)
	assert_eq(bot._find_spot(at, 1.0, at), at, "searched again once a building went")


# Prospecting (user, 2026-12-17): burrow 0 open, burrow 1 sealed far east, a sleeping den near
# in the north, and burrow 2 sealed behind that den to the north-north-east.
func _prospect_world() -> Dictionary[String, Vector2]:
	var places: Dictionary[String, Vector2] = {
		"open": CORE_AT + Vector2(-200, 0), "far": CORE_AT + Vector2(300, 0),
		"den": CORE_AT + Vector2(0, -150), "behind": CORE_AT + Vector2(20, -260)}
	bot.caves = true
	bot.set_nests({0: places["open"], 1: places["far"], 2: places["behind"]})
	bot.set_open_nests({0: PI})
	bot.set_dens([places["den"]], 40.0)
	bot.set_standing_dens([places["den"]])
	return places


func test_while_sealed_it_digs_only_to_burrows() -> void:
	var places: Dictionary[String, Vector2] = _prospect_world()
	assert_eq(bot._pick_dig_target(true), places["far"], "the sealed burrow the den doesn't stand in front of")
	assert_false(bot._dig_den)


func test_prospecting_picks_the_nearest_den_or_sealed_burrow() -> void:
	var places: Dictionary[String, Vector2] = _prospect_world()
	assert_eq(bot._pick_dig_target(false), places["den"], "the den is nearest; the open burrow isn't a target")
	assert_true(bot._dig_den)
	bot.prospect = false
	assert_eq(bot._pick_dig_target(false), places["far"], "with prospecting off only burrows (to open the world)")


func test_an_awake_den_stays_the_target_until_it_is_empty() -> void:
	var places: Dictionary[String, Vector2] = _prospect_world()
	bot._dig_target = bot._pick_dig_target(false)
	bot.set_dens([], 40.0) # It woke.
	assert_eq(bot._pick_dig_target(false), places["den"], "still standing: the camp fights it")
	bot.set_standing_dens([]) # Emptied or destroyed.
	assert_eq(bot._pick_dig_target(false), places["behind"], "then on to the next: no sleeping den in the way now")


func test_a_target_it_gave_up_on_is_skipped() -> void:
	var places: Dictionary[String, Vector2] = _prospect_world()
	bot._dig_skipped[places["den"]] = true
	assert_eq(bot._pick_dig_target(false), places["far"])
