extends GutTest
## Network: relays link within range, buildings hang off connected relays, the tree runs home
## and add_building / remove_building match a full rebuild.

const CORE_AT: Vector2 = Vector2(64, 64)

var layout: BuildingLayout
var network: Network


func before_each() -> void:
	layout = BuildingLayout.new(CORE_AT, 0.0)
	network = Network.new(CORE_AT, 24.0)


func _built(at: Vector2, kind: int) -> int:
	return layout.add(at, kind, 0)


# Whether a drawn link joins [param a] and [param b] (either way round).
func _linked(a: Vector2, b: Vector2) -> bool:
	for link: PackedVector2Array in network.links():
		if (link[0] == a and link[1] == b) or (link[0] == b and link[1] == a):
			return true
	return false


func test_building_near_core_is_linked_and_far_one_is_not() -> void:
	var near: int = _built(Vector2(80, 64), BuildingCatalog.GUN)
	var far: int = _built(Vector2(120, 64), BuildingCatalog.GUN)
	network.rebuild(layout)
	assert_true(network.is_linked(near))
	assert_false(network.is_linked(far))


func test_transmitter_chain_extends_reach() -> void:
	_built(Vector2(84, 64), BuildingCatalog.TRANSMITTER)
	_built(Vector2(104, 64), BuildingCatalog.TRANSMITTER)
	var far: int = _built(Vector2(120, 64), BuildingCatalog.GUN)
	network.rebuild(layout)
	assert_true(network.is_linked(far))


func test_only_transmitters_relay() -> void:
	# A built gun or generator in a chain toward the far gun: none of them relay.
	for kind: int in [BuildingCatalog.GUN, BuildingCatalog.GENERATOR]:
		layout = BuildingLayout.new(CORE_AT, 0.0)
		var middle: int = _built(Vector2(84, 64), kind)
		var far: int = _built(Vector2(104, 64), BuildingCatalog.GUN)
		network.rebuild(layout)
		assert_true(network.is_linked(middle), "kind %d next to the core is supplied" % kind)
		assert_false(network.is_linked(far), "kind %d must not pass the link on" % kind)


func test_buildings_link_straight_to_the_core() -> void:
	var gun: int = _built(Vector2(80, 64), BuildingCatalog.GUN)
	network.rebuild(layout)
	assert_eq(network.relay_of(gun), Network.CORE)
	assert_true(_linked(CORE_AT, Vector2(80, 64)))


func test_unbuilt_transmitter_does_not_relay() -> void:
	var blueprint: int = layout.add(Vector2(84, 64), BuildingCatalog.TRANSMITTER, 6)
	var far: int = _built(Vector2(104, 64), BuildingCatalog.GUN)
	network.rebuild(layout)
	assert_true(network.is_linked(blueprint), "the blueprint itself can be supplied")
	assert_false(network.is_linked(far), "but nothing links through it yet")


func test_cut_chain_disconnects_the_rest() -> void:
	var first: int = _built(Vector2(84, 64), BuildingCatalog.TRANSMITTER)
	_built(Vector2(104, 64), BuildingCatalog.TRANSMITTER)
	var far: int = _built(Vector2(120, 64), BuildingCatalog.GUN)
	layout.remove(first)
	network.rebuild(layout)
	assert_false(network.is_linked(far))


func test_the_tree_runs_home_through_the_relays() -> void:
	var t1: int = _built(Vector2(84, 64), BuildingCatalog.TRANSMITTER)
	var t2: int = _built(Vector2(104, 64), BuildingCatalog.TRANSMITTER)
	var gun: int = _built(Vector2(120, 64), BuildingCatalog.GUN)
	network.rebuild(layout)
	assert_eq(network.relay_of(gun), t2)
	assert_eq(network.parent_of(t2), t1)
	assert_eq(network.parent_of(t1), Network.CORE)
	assert_eq(network.connected_relays(), [Network.CORE, t1, t2] as Array[int], "nearest the core first")


func test_relays_in_reach_are_the_connected_ones_near_a_point() -> void:
	var t1: int = _built(Vector2(84, 64), BuildingCatalog.TRANSMITTER)
	layout.add(Vector2(64, 84), BuildingCatalog.TRANSMITTER, 6) # A blueprint: not a relay yet.
	network.rebuild(layout)
	var near: Array[int] = network.relays_in_reach(Vector2(74, 64))
	near.sort()
	assert_eq(near, [Network.CORE, t1] as Array[int])
	assert_eq(network.relays_in_reach(Vector2(104, 64)), [t1] as Array[int])


func test_blueprint_transmitters_relay_in_the_planned_network() -> void:
	var blueprint: int = layout.add(Vector2(84, 64), BuildingCatalog.TRANSMITTER, 6)
	var gun: int = layout.add(Vector2(104, 64), BuildingCatalog.GUN, 10)
	network.rebuild(layout)
	assert_false(network.is_linked(gun), "not connected while the transmitter is a blueprint")
	assert_true(network.is_planned_linked(gun), "but it will be once it is built")
	assert_true(network.is_planned_relay(blueprint))
	assert_false(network.is_relay(blueprint))


func test_planned_anchor_is_the_nearest_planned_relay_in_reach() -> void:
	var blueprint: int = layout.add(Vector2(84, 64), BuildingCatalog.TRANSMITTER, 6)
	network.rebuild(layout)
	assert_eq(network.planned_anchor_at(Vector2(70, 64)), Network.CORE)
	assert_eq(network.planned_anchor_at(Vector2(100, 64)), blueprint)
	assert_eq(network.planned_anchor_at(Vector2(120, 64)), Network.NONE, "out of every relay's reach")
	assert_eq(network.nearest_planned_relay(Vector2(120, 64)), blueprint)


func test_links_follow_the_current_relays() -> void:
	var relay: int = _built(Vector2(84, 64), BuildingCatalog.TRANSMITTER)
	_built(Vector2(100, 64), BuildingCatalog.GUN)
	network.rebuild(layout)
	assert_true(_linked(CORE_AT, Vector2(84, 64)))
	assert_true(_linked(Vector2(84, 64), Vector2(100, 64)))
	assert_false(_linked(CORE_AT, Vector2(100, 64)), "no link straight past the relay")
	layout.remove(relay)
	network.rebuild(layout)
	assert_false(_linked(CORE_AT, Vector2(84, 64)), "gone with the transmitter")


# No mesh (user, 2026-12-23): the drawn links are the tree; side by side relays both run home.
func test_drawn_links_are_the_tree() -> void:
	var lower: int = _built(Vector2(80, 72), BuildingCatalog.TRANSMITTER)
	_built(Vector2(80, 56), BuildingCatalog.TRANSMITTER)
	network.rebuild(layout)
	assert_false(_linked(Vector2(80, 56), Vector2(80, 72)), "siblings aren't drawn linked")
	assert_true(_linked(CORE_AT, Vector2(80, 72)))
	assert_eq(network.parent_of(lower), Network.CORE)
	assert_true(network.relays_in_reach(Vector2(80, 72)).has(Network.CORE), "in reach of the core")


# Placing or selling a turret or a blueprint transmitter changes only what it touches; the
# result is the same as a full rebuild.
func test_adding_and_removing_one_building_matches_a_rebuild() -> void:
	var relay: int = _built(Vector2(84, 64), BuildingCatalog.TRANSMITTER)
	network.rebuild(layout)
	var gun: int = layout.add(Vector2(100, 64), BuildingCatalog.GUN, 10)
	network.add_building(layout, gun)
	var blueprint: int = layout.add(Vector2(106, 64), BuildingCatalog.TRANSMITTER, 10)
	network.add_building(layout, blueprint)
	var far: int = layout.add(Vector2(126, 64), BuildingCatalog.GUN, 10)
	network.add_building(layout, far)
	_assert_same_as_rebuild([relay, gun, blueprint, far])
	assert_eq(network.relay_of(gun), relay)
	assert_false(network.is_linked(far), "not in reach of a built relay")
	assert_true(network.is_planned_linked(far), "the blueprint will reach it")
	layout.remove(blueprint)
	network.remove_building(layout, blueprint)
	_assert_same_as_rebuild([relay, gun, far])
	assert_false(network.is_planned_linked(far), "gone with the blueprint")
	layout.remove(gun)
	network.remove_building(layout, gun)
	_assert_same_as_rebuild([relay, far])
	assert_true(network.carries_nothing(relay), "nothing hangs off it any more")


func _assert_same_as_rebuild(slots: Array[int]) -> void:
	var fresh: Network = Network.new(CORE_AT, 24.0)
	fresh.rebuild(layout)
	for slot: int in slots + [Network.CORE]:
		assert_eq(network.relay_of(slot), fresh.relay_of(slot), "relay of %d" % slot)
		assert_eq(network.is_planned_linked(slot), fresh.is_planned_linked(slot), "planned %d" % slot)
		assert_eq(network.children(slot), fresh.children(slot), "children of %d" % slot)
		assert_eq(network.carries_nothing(slot), fresh.carries_nothing(slot), "carries %d" % slot)
	assert_eq(network.links().size(), fresh.links().size(), "drawn links")


func test_children_and_anchors_follow_each_rebuild() -> void:
	var relay: int = _built(Vector2(84, 64), BuildingCatalog.TRANSMITTER)
	var gun: int = _built(Vector2(100, 64), BuildingCatalog.GUN)
	network.rebuild(layout)
	assert_eq(network.children(relay), [gun] as Array[int])
	var version: int = network.version
	layout.remove(relay)
	network.rebuild(layout)
	assert_gt(network.version, version)
	assert_eq(network.children(relay), [] as Array[int], "a sold relay has no children")
	assert_eq(network.relay_of(gun), Network.NONE, "cut off with the relay")
