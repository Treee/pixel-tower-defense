extends GutTest
## SupplyQueue's fast pick gives the same answer as SupplyScheduler.pick (the tree walk), also
## while requests leave and come back within a frame.

const CORE_AT: Vector2 = Vector2(128, 128)

var buildings: Buildings
var relays: Array[int] = []
var slots: Array[int] = []


func before_each() -> void:
	var state: RunState = autofree(RunState.new())
	state.reset()
	buildings = autofree(Buildings.new())
	buildings.setup(state, CORE_AT, 4.0)
	relays.clear()
	slots.clear()
	# Two chains of transmitters out from the core, guns round every relay and the core.
	for direction: Vector2 in [Vector2.RIGHT, Vector2.LEFT]:
		for step: int in range(1, 4):
			var relay: int = buildings.place(CORE_AT + direction * 20.0 * step, BuildingCatalog.TRANSMITTER)
			buildings._deliver_power(relay, BuildingCatalog.COSTS[BuildingCatalog.TRANSMITTER])
			relays.append(relay)
	for center: Vector2 in [CORE_AT, CORE_AT + Vector2(20, 0), CORE_AT + Vector2(60, 0), CORE_AT + Vector2(-40, 0)]:
		for offset: Vector2 in [Vector2(0, 9), Vector2(0, -9), Vector2(6, 12), Vector2(-6, -12)]:
			var slot: int = buildings.place(center + offset, BuildingCatalog.GUN)
			if slot != BuildingLayout.NO_BUILDING:
				slots.append(slot)
	# A transmitter blueprint: a building in the tree, not a relay yet.
	slots.append(buildings.place(CORE_AT + Vector2(0, 20), BuildingCatalog.TRANSMITTER))


# Requests for every slot and relay (a damaged transmitter), with ties (several share a since).
func _requests(rng: RandomNumberGenerator) -> Dictionary[int, float]:
	var requests: Dictionary[int, float] = {}
	for slot: int in slots + relays:
		requests[slot] = float(rng.randi_range(0, 4))
	return requests


# Picks for the core and every relay agree, then takes [param rounds] picks out one by one,
# putting some back, and checks again after each.
func _check_same(rounds: int) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 7
	var queue: SupplyQueue = SupplyQueue.new(_requests(rng))
	var scheduler: SupplyScheduler = buildings.scheduler
	var network: Network = buildings.network
	var branches: Array[int] = [Network.CORE]
	branches.append_array(relays)
	var taken: Array[int] = []
	for round: int in rounds:
		for branch: int in branches:
			var reference: Dictionary[int, float] = queue.waiting.duplicate()
			assert_eq(queue.pick(branch, scheduler, network), scheduler.pick(branch, network, reference),
				"round %d, branch %d" % [round, branch])
		var picked: int = queue.pick(Network.CORE, scheduler, network)
		if picked == Network.NONE:
			break
		taken.append(picked)
		queue.erase(picked)
		if round % 3 == 2:
			var back: int = taken.pop_front()
			queue.put(back, float(rng.randi_range(0, 4))) # Back, maybe with another since.


func test_first_come_pick_matches_the_tree_walk() -> void:
	_check_same(30)


func test_round_robin_branches_match_the_tree_walk() -> void:
	buildings.toggle_supply_mode(relays[1])
	assert_false(buildings.scheduler.all_first_come(Network.CORE, buildings.network))
	assert_true(buildings.scheduler.all_first_come(relays[2], buildings.network))
	_check_same(30)


func test_a_new_order_changes_the_pick() -> void:
	var scheduler: SupplyScheduler = buildings.scheduler
	var network: Network = buildings.network
	var children: Array[int] = scheduler.connections(Network.CORE, network)
	var a: int = -1
	var b: int = -1
	for id: int in children:
		if not network.is_relay(id):
			if a < 0:
				a = id
			elif b < 0:
				b = id
	var queue: SupplyQueue = SupplyQueue.new({a: 1.0, b: 1.0} as Dictionary[int, float])
	assert_eq(queue.pick(Network.CORE, scheduler, network), a, "a tie goes to the earlier connection")
	buildings.move_connection(Network.CORE, b, -children.size())
	assert_eq(queue.pick(Network.CORE, scheduler, network), b, "moved first, it goes first")
