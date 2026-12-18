extends GutTest
## Network: relays link within range, buildings hang off connected relays, packets route
## through the relay chain.

const CORE_AT: Vector2 = Vector2(64, 64)

var layout: BuildingLayout
var network: Network


func before_each() -> void:
	layout = BuildingLayout.new(CORE_AT, 0.0)
	network = Network.new(CORE_AT, 24.0)


func _built(at: Vector2, kind: int) -> int:
	return layout.add(at, kind, 0)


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
	# A built gun, generator and extractor in a chain toward the far gun: none of them relay.
	for kind: int in [BuildingCatalog.GUN, BuildingCatalog.GENERATOR, BuildingCatalog.EXTRACTOR]:
		layout = BuildingLayout.new(CORE_AT, 0.0)
		var middle: int = _built(Vector2(84, 64), kind)
		var far: int = _built(Vector2(104, 64), BuildingCatalog.GUN)
		network.rebuild(layout)
		assert_true(network.is_linked(middle), "kind %d next to the core is supplied" % kind)
		assert_false(network.is_linked(far), "kind %d must not pass the link on" % kind)


func test_buildings_link_straight_to_the_core() -> void:
	var gun: int = _built(Vector2(80, 64), BuildingCatalog.GUN)
	network.rebuild(layout)
	assert_eq(network.path(Network.CORE, gun), PackedVector2Array([CORE_AT, Vector2(80, 64)]))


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


func test_path_from_core_runs_through_relays_to_target() -> void:
	var t1: int = _built(Vector2(84, 64), BuildingCatalog.TRANSMITTER)
	var t2: int = _built(Vector2(104, 64), BuildingCatalog.TRANSMITTER)
	var gun: int = _built(Vector2(120, 64), BuildingCatalog.GUN)
	network.rebuild(layout)
	var expected: PackedVector2Array = PackedVector2Array([CORE_AT, layout.position_of(t1),
		layout.position_of(t2), layout.position_of(gun)])
	assert_eq(network.path(Network.CORE, gun), expected)


func test_path_between_branches_meets_at_shared_relay() -> void:
	var east: int = _built(Vector2(84, 64), BuildingCatalog.TRANSMITTER)
	var west: int = _built(Vector2(44, 64), BuildingCatalog.TRANSMITTER)
	var generator: int = _built(Vector2(100, 64), BuildingCatalog.GENERATOR)
	var gun: int = _built(Vector2(28, 64), BuildingCatalog.GUN)
	network.rebuild(layout)
	var expected: PackedVector2Array = PackedVector2Array([layout.position_of(generator),
		layout.position_of(east), CORE_AT, layout.position_of(west), layout.position_of(gun)])
	assert_eq(network.path(generator, gun), expected)


func test_path_is_empty_when_target_is_cut_off() -> void:
	var far: int = _built(Vector2(120, 64), BuildingCatalog.GUN)
	network.rebuild(layout)
	assert_eq(network.path(Network.CORE, far).size(), 0)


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


func test_has_link_follows_the_current_links() -> void:
	var relay: int = _built(Vector2(84, 64), BuildingCatalog.TRANSMITTER)
	_built(Vector2(100, 64), BuildingCatalog.GUN)
	network.rebuild(layout)
	assert_true(network.has_link(CORE_AT, Vector2(84, 64)))
	assert_true(network.has_link(Vector2(84, 64), CORE_AT), "either way round")
	assert_true(network.has_link(Vector2(84, 64), Vector2(100, 64)))
	assert_false(network.has_link(CORE_AT, Vector2(100, 64)), "no link straight past the relay")
	layout.remove(relay)
	network.rebuild(layout)
	assert_false(network.has_link(CORE_AT, Vector2(84, 64)), "gone with the transmitter")


func test_next_hops_lead_one_relay_at_a_time() -> void:
	var near: int = _built(Vector2(84, 64), BuildingCatalog.TRANSMITTER)
	var far: int = _built(Vector2(104, 64), BuildingCatalog.TRANSMITTER)
	var gun: int = _built(Vector2(120, 64), BuildingCatalog.GUN)
	network.rebuild(layout)
	assert_eq(network.next_hops(Network.CORE, gun), [near] as Array[int])
	assert_eq(network.next_hops(near, gun), [far] as Array[int])
	assert_eq(network.next_hops(far, gun), [gun] as Array[int], "the target's relay hands it over")
	assert_eq(network.next_hops(gun, Network.CORE), [far] as Array[int], "a building leaves by its relay")
	assert_eq(network.next_hops(near, Network.CORE), [Network.CORE] as Array[int], "goods head home")
	assert_eq(network.next_hops(Network.CORE, Network.CORE), [] as Array[int], "already there")


# Transmitter mesh (user, 2026-12-16): relays link to their nearest relays in reach, not only
# to their hop toward the core.
func test_side_by_side_relays_link_and_both_lead_on() -> void:
	var upper: int = _built(Vector2(80, 56), BuildingCatalog.TRANSMITTER)
	var lower: int = _built(Vector2(80, 72), BuildingCatalog.TRANSMITTER)
	_built(Vector2(100, 64), BuildingCatalog.TRANSMITTER)
	var gun: int = _built(Vector2(116, 64), BuildingCatalog.GUN)
	network.rebuild(layout)
	assert_true(network.has_link(Vector2(80, 56), Vector2(80, 72)), "the two side by side link")
	assert_eq(network.next_hops(Network.CORE, gun), [upper, lower] as Array[int], "either way leads on")
	assert_eq(network.parent_of(lower), Network.CORE, "the tree still runs straight home")


func test_mesh_links_only_the_nearest_few() -> void:
	network.mesh_neighbors = 1
	# A row of relays 6 px apart, all hanging off the first in the tree: each links to its
	# nearest one (and its hop home), not to the ones further along though they are in reach.
	for x: int in [86, 92, 98, 104]:
		_built(Vector2(x, 64), BuildingCatalog.TRANSMITTER)
	network.rebuild(layout)
	assert_true(network.has_link(Vector2(98, 64), Vector2(104, 64)), "its nearest")
	assert_false(network.has_link(Vector2(92, 64), Vector2(104, 64)), "not past its nearest")
	network.mesh_neighbors = 4
	network.rebuild(layout)
	assert_true(network.has_link(Vector2(92, 64), Vector2(104, 64)), "with more neighbors it does")


func test_no_mesh_leaves_the_tree() -> void:
	network.mesh_neighbors = 0
	_built(Vector2(80, 56), BuildingCatalog.TRANSMITTER)
	_built(Vector2(80, 72), BuildingCatalog.TRANSMITTER)
	network.rebuild(layout)
	assert_false(network.has_link(Vector2(80, 56), Vector2(80, 72)), "siblings don't link")
	assert_true(network.has_link(CORE_AT, Vector2(80, 72)))


func test_children_and_paths_follow_each_rebuild() -> void:
	var relay: int = _built(Vector2(84, 64), BuildingCatalog.TRANSMITTER)
	var gun: int = _built(Vector2(100, 64), BuildingCatalog.GUN)
	network.rebuild(layout)
	assert_eq(network.children(relay), [gun] as Array[int])
	assert_eq(network.path(Network.CORE, gun).size(), 3)
	var version: int = network.version
	layout.remove(relay)
	network.rebuild(layout)
	assert_gt(network.version, version)
	assert_eq(network.children(relay), [] as Array[int], "a sold relay has no children")
	assert_true(network.path(Network.CORE, gun).is_empty(), "the cached path went with the relay")
