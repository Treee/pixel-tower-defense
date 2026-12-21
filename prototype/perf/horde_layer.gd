class_name HordeLayer
extends RefCounted
## The pixel horde inside GpuWorld (docs/pixel_horde_plan.md): every world pixel holds a stack
## of enemies of one kind, which flows toward the core down the game's flow field. GpuWorld
## owns one when [member GpuWorld.pixel_horde] is on and calls it from the render thread: it
## holds the horde's buffers and pipeline and records its passes into GpuWorld's compute list.
## Phase A: moving, blocking, biting buildings, hitting the core, drawing; no damage yet.

const SHADER: RDShaderFile = preload("res://prototype/perf/shaders/horde.glsl")
const MODE_SPAWN: int = 0
const MODE_PROPOSE: int = 1
const MODE_ACCEPT: int = 2
const MODE_APPLY: int = 3
const MODE_RENDER: int = 4
## Counters per tick: alive, reached the core, spawned, killed.
const STATS_WORDS: int = 4
## Ticks the passes keep running after the last spawn before a zero "alive" count may stop
## them (the readback runs a frame or two behind).
const SPAWN_GRACE_TICKS: int = 10

## The knobs, copied into each tick's push (GpuWorld sets them from its exports).
class Settings:
	var max_stack: int = 255
	var move_chance: float = 0.6
	var move_share: float = 0.25
	var crowd: float = 2.0
	var jitter: float = 0.6
	var bite: float = 0.5
	var core_damage: int = 1

var _rd: RenderingDevice
var _size: int = 0
var _shader: RID
var _pipeline: RID
var _set: RID
var _cells: RID
var _stats: RID
var _buffers: Array[RID] = []


## Render thread: makes the buffers and the uniform set over GpuWorld's textures and buffers.
func init(rd: RenderingDevice, size: int, world: RID, dist: RID, color: RID, height: RID, vis: RID,
		occupancy: RID, turrets: RID, building_damage: RID, world_stats: RID) -> void:
	_rd = rd
	_size = size
	var spirv: RDShaderSPIRV = SHADER.get_spirv()
	if spirv.compile_error_compute != "":
		push_error("horde.glsl: %s" % spirv.compile_error_compute)
		return
	_shader = _rd.shader_create_from_spirv(spirv)
	_pipeline = _rd.compute_pipeline_create(_shader)
	var pixels: int = size * size
	_cells = _zero_buffer(pixels * 4)
	var intent: RID = _zero_buffer(pixels * 4)
	var accepted: RID = _zero_buffer(pixels * 4)
	_stats = _zero_buffer(STATS_WORDS * 4)
	_buffers = [_cells, intent, accepted, _stats]
	_set = _rd.uniform_set_create([
		_image(0, world), _image(1, dist), _image(2, color), _image(3, height), _image(4, vis),
		_image(5, occupancy), _buffer(6, turrets), _buffer(7, building_damage), _buffer(8, world_stats),
		_buffer(9, _cells), _buffer(10, intent), _buffer(11, accepted), _buffer(12, _stats),
	] as Array[RDUniform], _shader, 0)


func is_ready() -> bool:
	return _pipeline.is_valid()


## Render thread, outside a compute list: every stack gone (new map, kill all).
func clear() -> void:
	if is_ready():
		_rd.buffer_clear(_cells, 0, _size * _size * 4)


## Render thread, outside a compute list: zeroes this tick's counters.
func clear_stats() -> void:
	if is_ready():
		_rd.buffer_clear(_stats, 0, STATS_WORDS * 4)


## Render thread: records one tick into [param list]. [param spawns] holds (x, y, radius, count)
## disks; [param simulate] false (paused) only draws the stacks where they are.
func record(list: int, settings: Settings, flow_size: int, cell_px: int, frame: int, dt: float,
		buildings_block: bool, spawns: Array[Vector4], simulate: bool) -> void:
	if not is_ready():
		return
	var groups: int = ceili(_size / 8.0)
	var base: PackedByteArray = _push([
		_size, _size, flow_size, flow_size,
		cell_px, 0, frame, dt,
		settings.max_stack, settings.move_chance, settings.move_share, settings.crowd,
		settings.jitter, int(buildings_block), settings.bite, settings.core_damage,
		0.0, 0.0, 0.0, 0,
	])
	_rd.compute_list_bind_compute_pipeline(list, _pipeline)
	_rd.compute_list_bind_uniform_set(list, _set, 0)
	if simulate:
		for disk: Vector4 in spawns:
			var push: PackedByteArray = _with_mode(base, MODE_SPAWN)
			push.encode_float(64, disk.x)
			push.encode_float(68, disk.y)
			push.encode_float(72, disk.z)
			push.encode_s32(76, int(disk.w))
			var side: int = ceili((disk.z * 2.0 + 2.0) / 8.0)
			_dispatch(list, push, side, side)
		for mode: int in [MODE_PROPOSE, MODE_ACCEPT, MODE_APPLY]:
			_dispatch(list, _with_mode(base, mode), groups, groups)
	_dispatch(list, _with_mode(base, MODE_RENDER), groups, groups)


## Render thread, after the compute list: reads this tick's counters back without stalling;
## [param done] gets (alive, reached core, spawned, killed).
func read_stats(done: Callable) -> void:
	if is_ready():
		_rd.buffer_get_data_async(_stats, func(data: PackedByteArray) -> void:
			if done.is_valid(): # The world may be gone by the time the GPU answers.
				done.call(data.decode_u32(0), data.decode_u32(4), data.decode_u32(8), data.decode_u32(12)), 0, STATS_WORDS * 4)


## Render thread, debugging only (stalls the GPU): every cell, one uint per pixel.
func debug_cells() -> PackedInt32Array:
	return _rd.buffer_get_data(_cells).to_int32_array() if is_ready() else PackedInt32Array()


func free_gpu() -> void:
	if _rd == null:
		return
	# Freeing the shader also frees its pipeline and uniform set.
	if _shader.is_valid():
		_rd.free_rid(_shader)
	for rid: RID in _buffers:
		if rid.is_valid():
			_rd.free_rid(rid)
	_buffers.clear()


## Radius of a spawn disk for [param count] enemies: about half full at [param max_stack].
static func spawn_radius(count: int, max_stack: int) -> float:
	return maxf(2.0, sqrt(count / (maxf(max_stack, 1.0) * 0.5) / PI))


# --- Helpers -------------------------------------------------------------------

func _dispatch(list: int, push: PackedByteArray, groups_x: int, groups_y: int) -> void:
	_rd.compute_list_set_push_constant(list, push, push.size())
	_rd.compute_list_dispatch(list, groups_x, groups_y, 1)
	_rd.compute_list_add_barrier(list)


func _with_mode(push: PackedByteArray, mode: int) -> PackedByteArray:
	var copy: PackedByteArray = push.duplicate()
	copy.encode_s32(20, mode)
	return copy


func _buffer(binding: int, rid: RID) -> RDUniform:
	var uniform: RDUniform = RDUniform.new()
	uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	uniform.binding = binding
	uniform.add_id(rid)
	return uniform


func _image(binding: int, rid: RID) -> RDUniform:
	var uniform: RDUniform = RDUniform.new()
	uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	uniform.binding = binding
	uniform.add_id(rid)
	return uniform


func _zero_buffer(size_bytes: int) -> RID:
	var zeros: PackedByteArray = PackedByteArray()
	zeros.resize(size_bytes)
	return _rd.storage_buffer_create(size_bytes, zeros)


## Packs ints and floats as 4-byte push-constant values, padded to a multiple of 16 bytes.
static func _push(values: Array) -> PackedByteArray:
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(ceili(values.size() / 4.0) * 16)
	for i: int in values.size():
		var value: Variant = values[i]
		if value is float:
			bytes.encode_float(i * 4, value)
		else:
			bytes.encode_s32(i * 4, value)
	return bytes
