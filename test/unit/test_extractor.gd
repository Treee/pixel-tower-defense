extends GutTest
## Extractors (user, 2026-12-28; #45): they stand on a vent's middle and nowhere else, snap onto a
## vent near the mouse, and turn its gas into rubble at each gas's own rate, straight to the core.

const CORE_AT: Vector2 = Vector2(64, 64)
const WORLD: int = 128
const EXPLOSIVE_AT: Vector2 = Vector2(90.5, 64.5)
const POISON_AT: Vector2 = Vector2(64.5, 90.5)

var _state: RunState
var _buildings: Buildings
var _actions: PlayerActions


func before_each() -> void:
	_state = autofree(RunState.new())
	_state.reset()
	_buildings = autofree(Buildings.new())
	_buildings.setup(_state, CORE_AT, 4.0)
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(WORLD * WORLD)
	_put_vent(bytes, EXPLOSIVE_AT, WorldMasks.VENT_EXPLOSIVE)
	_put_vent(bytes, POISON_AT, 0)
	var masks: WorldMasks = WorldMasks.new(WORLD)
	masks.update(bytes)
	_buildings.set_masks(masks)
	_actions = autofree(PlayerActions.new())
	_actions.setup(_state, _buildings, WORLD)
	_actions.set_masks(masks)


# The bits masks.glsl gives a vent with its middle at [param at].
func _put_vent(bytes: PackedByteArray, at: Vector2, gas_bit: int) -> void:
	for y: int in range(-4, 5):
		for x: int in range(-4, 5):
			bytes[(floori(at.y) + y) * WORLD + floori(at.x) + x] = WorldMasks.BODY_ON_VENT
	bytes[floori(at.y) * WORLD + floori(at.x)] |= WorldMasks.VENT | WorldMasks.VENT_MIDDLE | gas_bit


func _extractor(at: Vector2) -> int:
	var slot: int = _buildings.place(at, BuildingCatalog.EXTRACTOR)
	_buildings.debug_complete(slot)
	return slot


# The rubble gained in [param seconds].
func _income(seconds: float) -> int:
	var before: int = _state.amount_of(ResourceCatalog.RUBBLE)
	for i: int in roundi(seconds / 0.05):
		_buildings._process(0.05)
	return _state.amount_of(ResourceCatalog.RUBBLE) - before


func test_only_goes_on_a_vent() -> void:
	assert_eq(_actions.refusal(EXPLOSIVE_AT, [], BuildingCatalog.EXTRACTOR), "")
	assert_true(_actions.can_place(EXPLOSIVE_AT, BuildingCatalog.EXTRACTOR))
	for off: Vector2 in [EXPLOSIVE_AT + Vector2(1, 0), Vector2(40.5, 40.5)]:
		assert_eq(_actions.refusal(off, [], BuildingCatalog.EXTRACTOR), "Only goes on a gas vent")
		assert_false(_actions.can_place(off, BuildingCatalog.EXTRACTOR))
	assert_false(_actions.can_place(EXPLOSIVE_AT, BuildingCatalog.GUN), "nothing else goes there")
	assert_eq(_actions.refusal(EXPLOSIVE_AT, [], BuildingCatalog.GUN), "Only an extractor goes on a vent")


func test_snaps_onto_a_vent_in_reach() -> void:
	assert_eq(_actions.snap(POISON_AT + Vector2(3, -2), BuildingCatalog.EXTRACTOR), POISON_AT)
	var far: Vector2 = POISON_AT + Vector2(PlayerActions.VENT_SNAP + 1, 0)
	assert_eq(_actions.snap(far, BuildingCatalog.EXTRACTOR), far, "too far")
	assert_eq(_actions.snap(POISON_AT + Vector2(1, 0), BuildingCatalog.GUN), POISON_AT + Vector2(1, 0), "only extractors")


func test_fog_hides_vents() -> void:
	var dark: PackedByteArray = PackedByteArray()
	dark.resize(WORLD * WORLD * 4)
	_actions.set_visibility(dark)
	assert_eq(_actions.snap(POISON_AT + Vector2(1, 0), BuildingCatalog.EXTRACTOR), POISON_AT + Vector2(1, 0))
	assert_eq(_actions.refusal(POISON_AT, [], BuildingCatalog.EXTRACTOR), "Not in sight")


func test_each_gas_pays_its_own_rate() -> void:
	_extractor(EXPLOSIVE_AT)
	assert_almost_eq(_income(10.0), roundi(_buildings.explosive_rubble_rate * 10.0), 1)
	_extractor(POISON_AT)
	assert_almost_eq(_income(10.0), roundi((_buildings.explosive_rubble_rate + _buildings.poison_rubble_rate) * 10.0), 1)


func test_a_blueprint_a_dark_one_and_a_ruin_pay_nothing() -> void:
	var slot: int = _buildings.place(POISON_AT, BuildingCatalog.EXTRACTOR)
	assert_eq(_buildings.extract_rate(), 0.0, "a blueprint")
	_buildings.debug_complete(slot)
	assert_eq(_buildings.extract_rate(), _buildings.poison_rubble_rate)
	_buildings._dark_until[slot] = _buildings._clock + 5.0
	assert_eq(_buildings.extract_rate(), 0.0, "dark")
	_buildings._dark_until.clear()
	_buildings.ruin(slot)
	assert_eq(_buildings.extract_rate(), 0.0, "a ruin")


func test_moves_only_to_another_vent() -> void:
	var slot: int = _extractor(EXPLOSIVE_AT)
	assert_false(_actions.move([slot] as Array[int], Vector2(10, 0)))
	assert_true(_actions.move([slot] as Array[int], POISON_AT - EXPLOSIVE_AT))
	assert_eq(_buildings.extract_rate(), _buildings.poison_rubble_rate, "pays for the vent it stands on now")


func test_the_inspector_shows_what_it_makes() -> void:
	var info: BuildingInfo = _buildings.info(_extractor(EXPLOSIVE_AT))
	assert_true(InspectorText.stats(info).has(PackedStringArray(["Makes", "2 rubble/s"])))
	assert_true(InspectorText.stats(info).has(PackedStringArray(["Vent", "Explosive Gas"])))


func test_black_ground_hides_what_was_never_seen() -> void:
	var dark: PackedByteArray = PackedByteArray()
	dark.resize(WORLD * WORLD * 4)
	_actions.set_visibility(dark)
	assert_false(_actions.is_hidden(POISON_AT), "the known map hides nothing")
	_actions.undiscovered_black = true
	for kind: int in [BuildingCatalog.GUN, BuildingCatalog.EXTRACTOR]:
		assert_eq(_actions.refusal(POISON_AT, [], kind), "Undiscovered ground")
	var seen: PackedByteArray = PackedByteArray()
	seen.resize(WORLD * WORLD)
	seen.fill(WorldMasks.EXPLORED)
	_put_vent(seen, POISON_AT, WorldMasks.EXPLORED)
	var masks: WorldMasks = WorldMasks.new(WORLD)
	masks.update(seen)
	_actions.set_masks(masks)
	assert_false(_actions.is_hidden(POISON_AT), "seen before stays known")
	assert_eq(_actions.refusal(POISON_AT, [], BuildingCatalog.GUN), "Only an extractor goes on a vent")
	_actions.set_visibility(PackedByteArray())
	assert_false(_actions.is_hidden(EXPLOSIVE_AT), "all in sight with fog off")
