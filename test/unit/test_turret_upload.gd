extends GutTest
## How GpuWorld groups a tick's turret records and brush strokes, so a big base goes to the GPU
## in a few calls instead of one per building (2026-12-28).


# Records for [param slots] slots, each starting with its own slot number, and the flags of the
# [param changed] ones.
func _runs(slots: int, changed: Array[int]) -> Array[GpuWorld.RecordRun]:
	var records: PackedByteArray = PackedByteArray()
	records.resize(slots * GpuWorld.TURRET_BYTES)
	for slot: int in slots:
		records.encode_u32(slot * GpuWorld.TURRET_BYTES, slot)
	var flags: PackedByteArray = PackedByteArray()
	flags.resize(slots)
	for slot: int in changed:
		flags[slot] = 1
	return GpuWorld._record_runs(records, flags)


func test_neighboring_slots_share_a_run() -> void:
	var runs: Array[GpuWorld.RecordRun] = _runs(10, [9, 4, 3])
	assert_eq(runs.size(), 2, "3-4, and 9 at the very end")
	assert_eq(runs[0].slot, 3)
	assert_eq(runs[0].bytes.size(), 2 * GpuWorld.TURRET_BYTES)
	assert_eq(runs[0].bytes.decode_u32(GpuWorld.TURRET_BYTES), 4)
	assert_eq(runs[1].slot, 9)
	assert_eq(runs[1].bytes.size(), GpuWorld.TURRET_BYTES)
	assert_eq(runs[1].bytes.decode_u32(0), 9)


func test_no_changes_make_no_runs() -> void:
	assert_eq(_runs(10, []).size(), 0)


func test_deliveries_go_into_the_new_record_and_the_rest_stay() -> void:
	var world: GpuWorld = autofree(GpuWorld.new())
	world.max_turrets = 8
	world.set_turret(1, Vector2(10, 10), BuildingCatalog.GUN)
	world.set_turret_element(1, ElementCatalog.FROST)
	var tick: GpuWorld.TickInput = GpuWorld.TickInput.new()
	tick.ammo_adds = {1: Vector2(5.0, 2.0), 6: Vector2(1.0, 1.0)}
	tick.element_adds = {1: 3.0, 6: 4.0}
	world._fold_adds(tick)
	var start: int = GpuWorld.TURRET_BYTES
	assert_eq(world._records.decode_float(start + GpuWorld.ADDS_OFFSET), 5.0)
	assert_eq(world._records.decode_float(start + GpuWorld.ADDS_OFFSET + 4), 2.0)
	assert_eq(world._records.decode_float(start + GpuWorld.ELEMENT_ADD_OFFSET), 3.0)
	assert_eq(world._records.decode_u32(start + GpuWorld.ELEMENT_OFFSET), ElementCatalog.FROST)
	assert_eq(tick.ammo_adds.keys(), [6], "slot 6 has no new record")
	assert_eq(tick.element_adds.keys(), [6])


func test_a_reused_slot_starts_from_an_empty_record() -> void:
	var world: GpuWorld = autofree(GpuWorld.new())
	world.max_turrets = 8
	world.set_turret(1, Vector2(10, 10), BuildingCatalog.GUN, 7.0, 3.0, 50.0, 4.0)
	var tick: GpuWorld.TickInput = GpuWorld.TickInput.new()
	tick.ammo_adds = {1: Vector2(5.0, 2.0)}
	world._fold_adds(tick)
	world.clear_turret(1)
	var start: int = GpuWorld.TURRET_BYTES
	var wanted: PackedByteArray = PackedByteArray()
	wanted.resize(GpuWorld.TURRET_BYTES)
	wanted.encode_u32(16, GpuWorld.TURRET_NONE)
	assert_eq(world._records.slice(start, start + GpuWorld.TURRET_BYTES), wanted)


func test_strokes_batch_only_while_radius_and_material_stay_the_same() -> void:
	var queue: Array[GpuWorld.PaintBatch] = []
	var strokes: Array[Vector2i] = [Vector2i(2, 0), Vector2i(2, 0), Vector2i(2, 7), Vector2i(1, 7), Vector2i(2, 0)]
	for i: int in strokes.size():
		GpuWorld._queue_stroke(queue, Vector2i(i, 10 + i), strokes[i].x, strokes[i].y)
	var found: Array[Vector3i] = []
	for batch: GpuWorld.PaintBatch in queue:
		found.append(Vector3i(batch.count(), batch.radius, batch.material))
	var wanted: Array[Vector3i] = [Vector3i(2, 2, 0), Vector3i(1, 2, 7), Vector3i(1, 1, 7), Vector3i(1, 2, 0)]
	assert_eq(found, wanted, "in order, so later strokes still paint over earlier ones")
	assert_eq(queue[0].centers, PackedInt32Array([0, 10, 1, 11]))


func test_strokes_past_one_tick_wait_for_the_next() -> void:
	var queue: Array[GpuWorld.PaintBatch] = []
	for i: int in GpuWorld.MAX_PAINTS + 1:
		GpuWorld._queue_stroke(queue, Vector2i(i, 0), 2, 0)
	for batch: GpuWorld.PaintBatch in queue:
		assert_true(batch.count() <= GpuWorld.MAX_GROUPS, "a batch fits one dispatch")
	var taken: int = 0
	var ticks: int = 0
	while not queue.is_empty() and ticks < 5:
		var strokes: int = 0
		for batch: GpuWorld.PaintBatch in GpuWorld._take_paints(queue):
			strokes += batch.count()
		assert_true(strokes <= GpuWorld.MAX_PAINTS, "a tick's strokes fit the buffer")
		taken += strokes
		ticks += 1
	assert_eq(taken, GpuWorld.MAX_PAINTS + 1, "none are lost")
