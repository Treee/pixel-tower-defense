extends GutTest
## LinkGate: each link lets at most `capacity` packets per second in, per direction.

const A: Vector2 = Vector2(0, 0)
const B: Vector2 = Vector2(10, 0)
const C: Vector2 = Vector2(0, 10)

var gate: LinkGate


func before_each() -> void:
	gate = LinkGate.new(4.0)


func test_a_free_link_lets_one_in_then_is_busy() -> void:
	assert_true(gate.try_enter(A, B, 0.0))
	assert_false(gate.try_enter(A, B, 0.0), "a second packet in the same instant waits")
	assert_true(gate.try_enter(A, B, 0.25), "free again after 1 / capacity seconds")


func test_load_reads_idle_busy_and_fades() -> void:
	assert_eq(gate.load(A, B, 0.0), 0.0, "an unused link is idle")
	for i: int in 40: # Full for 10 s.
		gate.try_enter(A, B, i * 0.25)
	assert_gt(gate.load(A, B, 10.0), 0.9, "a link used at capacity reads (nearly) full")
	assert_lt(gate.load(A, B, 16.0), 0.1, "it fades once packets stop")
	assert_eq(gate.load(B, A, 10.0), 0.0, "the way back is measured on its own")


func test_directions_and_links_are_separate() -> void:
	assert_true(gate.try_enter(A, B, 0.0))
	assert_true(gate.try_enter(B, A, 0.0), "the way back is its own lane")
	assert_true(gate.try_enter(A, C, 0.0), "another link from the same relay")


func test_throughput_matches_capacity() -> void:
	# Try every frame (60 fps) for 10 seconds: about 4 per second get through.
	var passed: int = 0
	for frame: int in 600:
		if gate.try_enter(A, B, frame / 60.0):
			passed += 1
	assert_between(passed, 39, 41)


func test_slow_frames_keep_full_throughput() -> void:
	# 3x speed in a heavy fight: 0.1 game s per frame, every waiting packet tries each frame.
	gate = LinkGate.new(16.0)
	var passed: int = 0
	for frame: int in 100:
		for packet: int in 10:
			if gate.try_enter(A, B, frame * 0.1):
				passed += 1
	assert_between(passed, 155, 162, "about 16 a second over 10 s, not one a frame")


func test_an_idle_link_lets_no_burst_in() -> void:
	gate = LinkGate.new(16.0)
	assert_true(gate.try_enter(A, B, 5.0))
	assert_false(gate.try_enter(A, B, 5.0), "idle for long: one now, the next after 1 / capacity")


func test_a_node_scale_widens_every_link_touching_it() -> void:
	gate.set_node_scale(B, 2.0)
	assert_almost_eq(gate.capacity_of(A, B), 8.0, 0.001)
	assert_almost_eq(gate.capacity_of(B, A), 8.0, 0.001, "both directions")
	assert_almost_eq(gate.capacity_of(A, C), 4.0, 0.001, "links away from it keep the base")
	var passed: int = 0
	for frame: int in 600:
		if gate.try_enter(A, B, frame / 60.0):
			passed += 1
	assert_between(passed, 79, 81, "twice the packets get through")
	gate.clear_node_scales()
	assert_almost_eq(gate.capacity_of(A, B), 4.0, 0.001)


func test_zero_capacity_is_unlimited() -> void:
	gate.capacity = 0.0
	for i: int in 10:
		assert_true(gate.try_enter(A, B, 0.0))


func test_forget_idle_keeps_busy_links() -> void:
	gate.try_enter(A, B, 0.0)
	gate.forget_idle(0.1)
	assert_false(gate.is_free(A, B, 0.1), "still busy, so still remembered")
	gate.forget_idle(5.0)
	assert_true(gate.is_free(A, B, 5.0))
