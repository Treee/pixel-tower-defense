class_name HordeField
extends Node
## Billion horde prototype, GPU side: the horde as a density field (enemies per pixel) that
## flows to the core through cave terrain, presses on walls and burns under flamethrowers.
## All RenderingDevice work runs on the render thread (RenderingServer.call_on_render_thread);
## the sim ticks once per physics frame. Shown through [member texture].

## Totals of one tick, read back from the GPU.
signal tick_read(kills: float, core_hits: float, alive: float, spawned: float, walls_lost: int)
signal gpu_time_measured(gpu_ms: float)
## Each flamethrower's HP (x, y, range, hp per slot), read back every few ticks.
signal flamers_read(flamers: PackedVector4Array)

const SHADER: RDShaderFile = preload("res://prototype/horde/shaders/horde.glsl")
const MODE_GENERATE: int = 0
const MODE_RELAX: int = 1
const MODE_FLUX: int = 2
const MODE_GATHER: int = 3
const MODE_RENDER: int = 4
const MODE_PAINT: int = 5
const PAINT_WALL: int = 0
const PAINT_ERASE: int = 1
const MAX_SOURCES: int = 16
const STATS_WORDS: int = 8
const FLAMERS_READ_TICKS: int = 10
const TIMESTAMP_START: String = "horde_start"
const TIMESTAMP_END: String = "horde_end"

@export_group("Map")
## Side of the square map in sim pixels (try 512 and 2048).
@export var world_size: int = 512
## Render pixels per sim pixel: room to draw a creature inside each pixel.
@export_range(1, 8) var render_scale: int = 4
@export var world_seed: int = 1
@export_range(1, 16) var source_count: int = 6
@export var core_radius: float = 10.0
@export var clear_radius: float = 36.0
@export var tunnel_width: float = 8.0
@export var source_radius: float = 6.0

@export_group("Flow")
## How strongly density pushes the horde apart (sideways spread, piling up behind walls).
@export var pressure: float = 0.05
## Share of a pixel's horde that can move per tick on a slope of 1.
@export var flow_rate: float = 0.25
## Distance-field steps per tick (it tracks walls appearing and breaking).
@export var relax_per_tick: int = 8

@export_group("Waves")
## Enemies per tick over all sources, before surges.
@export var spawn_rate: float = 600.0
## Seconds between surge peaks.
@export var surge_period: float = 25.0
## 0 = steady stream; 1 = rate swings from 0 to twice the base.
@export_range(0.0, 1.0) var surge_strength: float = 0.8

@export_group("Weapons and walls")
## Flame removes flame_flat + flame_frac x density per tick from a fully lit pixel.
@export var flame_frac: float = 0.06
@export var flame_flat: float = 0.5
@export var flamer_range: float = 26.0
@export var flamer_hp: float = 100.0
## HP a flamethrower loses per enemy standing on it per tick.
@export var flamer_damage: float = 0.002
@export var max_flamers: int = 64
@export var wall_hp: float = 100.0
## HP a wall pixel loses per enemy pressing on it per tick.
@export var wall_damage: float = 0.0005
## Distance-field cost of crossing a wall pixel (a walled-in core is still "reachable").
@export var wall_cost: float = 30.0

@export_group("Look")
## Sim pixels per creature.
@export var creature_size: float = 2.0

var texture: Texture2DRD = Texture2DRD.new()
## 0 = creatures, 1 = density heat map.
var view_mode: int = 0
var paused: bool = false
## Cursor flame (the player's hand-held burner).
var hand_on: bool = false
var hand_pos: Vector2 = Vector2.ZERO
var hand_radius: float = 8.0
var core: Vector2:
	get:
		return Vector2(world_size, world_size) * 0.5
var source_points: PackedVector2Array = PackedVector2Array()

var _rd: RenderingDevice
var _shader: RID
var _pipeline: RID
var _buffers: Array[RID] = []
var _solid: RID
var _dens: Array[RID] = []
var _dist: Array[RID] = []
var _flamers_buf: RID
var _sources_buf: RID
var _stats_buf: RID
var _render_tex: RID
## Uniform sets by density parity * 2 + distance parity.
var _sets: Array[RID] = []
var _dens_parity: int = 0
var _texture_assigned: bool = false
var _flamers: PackedVector4Array = PackedVector4Array()
var _flamer_updates: Dictionary[int, Vector4] = {}
var _paints: Array[Vector4] = []
var _generate_pending: bool = true
var _tick_count: int = 0
var _time: float = 0.0


func _ready() -> void:
	relax_per_tick += relax_per_tick % 2
	_flamers.resize(max_flamers)
	_place_sources()
	RenderingServer.call_on_render_thread(_init_gpu)


func _exit_tree() -> void:
	RenderingServer.call_on_render_thread(_free_gpu)


func _process(_delta: float) -> void:
	if not _texture_assigned and _render_tex.is_valid():
		texture.texture_rd_rid = _render_tex
		_texture_assigned = true
	RenderingServer.call_on_render_thread(_report_gpu_time)


func _physics_process(delta: float) -> void:
	if paused:
		return
	_time += delta
	var surge: float = 1.0 + surge_strength * sin(_time * TAU / surge_period)
	var push: PackedByteArray = _base_push(spawn_rate * surge)
	var paints: Array[Vector4] = _paints.duplicate()
	_paints.clear()
	var flamer_updates: Dictionary[int, Vector4] = _flamer_updates.duplicate()
	_flamer_updates.clear()
	var generate: bool = _generate_pending
	_generate_pending = false
	_tick_count += 1
	RenderingServer.call_on_render_thread(
		_gpu_tick.bind(push, paints, flamer_updates, generate, _tick_count % FLAMERS_READ_TICKS == 0))


## Current enemies per tick from all sources (base x surge).
func current_spawn_rate() -> float:
	return spawn_rate * (1.0 + surge_strength * sin(_time * TAU / surge_period))


func regenerate(new_seed: int) -> void:
	world_seed = new_seed
	_place_sources()
	_flamers.fill(Vector4.ZERO)
	for i: int in max_flamers:
		_flamer_updates[i] = Vector4.ZERO
	_generate_pending = true


## Places a flamethrower at [param at]; returns false when every slot is taken.
func add_flamer(at: Vector2) -> bool:
	for i: int in max_flamers:
		if _flamers[i].w <= 0.0:
			_flamers[i] = Vector4(at.x, at.y, flamer_range, flamer_hp)
			_flamer_updates[i] = _flamers[i]
			return true
	return false


## Removes the flamethrower nearest [param at] within [param reach].
func remove_flamer_near(at: Vector2, reach: float) -> void:
	for i: int in max_flamers:
		var f: Vector4 = _flamers[i]
		if f.w > 0.0 and Vector2(f.x, f.y).distance_to(at) <= reach:
			_flamers[i] = Vector4.ZERO
			_flamer_updates[i] = Vector4.ZERO
			return


## Debug: walls in a ring round the core (open floor only), to test pressure with no way round.
func debug_wall_ring(radius: float, thickness: float) -> void:
	var steps: int = ceili(TAU * radius / thickness)
	for i: int in steps:
		paint_wall(core + Vector2.from_angle(TAU * i / steps) * radius, thickness)


## Debug: solid, density and distance in a square of side 2 * [param reach] + 1 round
## [param cell] (rows top to bottom). Reads the GPU synchronously: debugging only.
func debug_sample(cell: Vector2i, reach: int = 1) -> Dictionary:
	var rows: Dictionary = {"solid": [], "dens": [], "dist": []}
	var names: Array[String] = ["solid", "dens", "dist"]
	var rids: Array[RID] = [_solid, _dens[_dens_parity], _dist[0]]
	for n: int in names.size():
		var data: PackedFloat32Array = _rd.buffer_get_data(rids[n]).to_float32_array()
		for y: int in range(cell.y - reach, cell.y + reach + 1):
			var row: Array[float] = []
			for x: int in range(cell.x - reach, cell.x + reach + 1):
				row.append(snappedf(data[y * world_size + x], 0.01))
			rows[names[n]].append(row)
	return rows


func flamers() -> PackedVector4Array:
	return _flamers


func paint_wall(at: Vector2, radius: float) -> void:
	_paints.append(Vector4(at.x, at.y, radius, PAINT_WALL))


func erase_walls(at: Vector2, radius: float) -> void:
	_paints.append(Vector4(at.x, at.y, radius, PAINT_ERASE))


# Spawn points sit near the map edge, spread round it with some jitter.
func _place_sources() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = world_seed
	source_points.clear()
	var half: float = world_size * 0.5
	var start: float = rng.randf() * TAU
	for i: int in source_count:
		var angle: float = start + TAU * i / source_count + rng.randf_range(-0.3, 0.3)
		var dir: Vector2 = Vector2.from_angle(angle)
		# Out to the square's edge along this direction, minus a margin.
		var reach: float = (half - 14.0) / maxf(absf(dir.x), absf(dir.y))
		source_points.append(core + dir * reach)


func _base_push(rate: float) -> PackedByteArray:
	var active_flamers: int = 0
	for i: int in max_flamers:
		if _flamers[i].w > 0.0:
			active_flamers = i + 1
	return _push([
		0, world_size, render_scale, _time,
		core.x, core.y, core_radius, pressure,
		flow_rate, rate, source_count, active_flamers,
		flame_frac, flame_flat, wall_damage, wall_cost,
		hand_pos.x, hand_pos.y, hand_radius, 1 if hand_on else 0,
		world_seed, view_mode, flamer_damage, creature_size,
		wall_hp, 0, clear_radius, tunnel_width,
	])


# --- Render thread -------------------------------------------------------------

func _init_gpu() -> void:
	_rd = RenderingServer.get_rendering_device()
	var spirv: RDShaderSPIRV = SHADER.get_spirv()
	if spirv.compile_error_compute != "":
		push_error("horde.glsl: %s" % spirv.compile_error_compute)
		return
	_shader = _rd.shader_create_from_spirv(spirv)
	_pipeline = _rd.compute_pipeline_create(_shader)
	var cells: int = world_size * world_size
	_solid = _zero_buffer(cells * 4)
	_dens = [_zero_buffer(cells * 4), _zero_buffer(cells * 4)]
	_dist = [_zero_buffer(cells * 4), _zero_buffer(cells * 4)]
	var flux: RID = _zero_buffer(cells * 16)
	var gore: RID = _zero_buffer(cells * 4)
	var flame: RID = _zero_buffer(cells * 4)
	_flamers_buf = _zero_buffer(max_flamers * 16)
	_sources_buf = _zero_buffer(MAX_SOURCES * 16)
	_stats_buf = _zero_buffer(STATS_WORDS * 4)
	_buffers = [_solid, flux, gore, flame, _flamers_buf, _sources_buf, _stats_buf]
	_buffers.append_array(_dens)
	_buffers.append_array(_dist)
	var fmt: RDTextureFormat = RDTextureFormat.new()
	fmt.width = world_size * render_scale
	fmt.height = world_size * render_scale
	fmt.format = RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM
	fmt.usage_bits = RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
	_render_tex = _rd.texture_create(fmt, RDTextureView.new())
	for dens_parity: int in 2:
		for dist_parity: int in 2:
			var uniforms: Array[RDUniform] = [
				_buffer(0, _solid),
				_buffer(1, _dens[dens_parity]), _buffer(2, _dens[1 - dens_parity]),
				_buffer(3, _dist[dist_parity]), _buffer(4, _dist[1 - dist_parity]),
				_buffer(5, flux), _buffer(6, gore), _buffer(7, flame),
				_buffer(8, _flamers_buf), _buffer(9, _sources_buf), _buffer(10, _stats_buf),
				_image(11, _render_tex),
			]
			_sets.append(_rd.uniform_set_create(uniforms, _shader, 0))


func _gpu_tick(push: PackedByteArray, paints: Array[Vector4], flamer_updates: Dictionary[int, Vector4],
		generate: bool, read_flamers: bool) -> void:
	if not _pipeline.is_valid():
		return
	for slot: int in flamer_updates:
		var bytes: PackedByteArray = PackedVector4Array([flamer_updates[slot]]).to_byte_array()
		_rd.buffer_update(_flamers_buf, slot * 16, 16, bytes)
	if generate:
		_upload_sources()
	_rd.buffer_clear(_stats_buf, 0, STATS_WORDS * 4)
	var groups: int = ceili(world_size / 8.0)
	_rd.capture_timestamp(TIMESTAMP_START)
	var list: int = _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(list, _pipeline)
	var relax_steps: int = relax_per_tick
	if generate:
		_dens_parity = 0
		_dispatch(list, _sets[0], _with_mode(push, MODE_GENERATE), groups, groups)
		# The field must reach every corner before the horde can find its way.
		relax_steps = world_size * 3 + (world_size * 3) % 2
	for paint: Vector4 in paints:
		var paint_push: PackedByteArray = _with_mode(push, MODE_PAINT)
		paint_push.encode_float(64, paint.x)
		paint_push.encode_float(68, paint.y)
		paint_push.encode_float(72, paint.z)
		paint_push.encode_s32(100, int(paint.w))
		_dispatch(list, _sets[_dens_parity * 2], paint_push, groups, groups)
	var relax_push: PackedByteArray = _with_mode(push, MODE_RELAX)
	for i: int in relax_steps:
		_dispatch(list, _sets[_dens_parity * 2 + i % 2], relax_push, groups, groups)
	var tick_set: RID = _sets[_dens_parity * 2]
	_dispatch(list, tick_set, _with_mode(push, MODE_FLUX), groups, groups)
	_dispatch(list, tick_set, _with_mode(push, MODE_GATHER), groups, groups)
	var render_groups: int = ceili(world_size * render_scale / 8.0)
	_dispatch(list, tick_set, _with_mode(push, MODE_RENDER), render_groups, render_groups)
	_rd.compute_list_end()
	_rd.capture_timestamp(TIMESTAMP_END)
	_dens_parity = 1 - _dens_parity
	_rd.buffer_get_data_async(_stats_buf, _on_stats_read, 0, STATS_WORDS * 4)
	if read_flamers:
		_rd.buffer_get_data_async(_flamers_buf, _on_flamers_read)


func _upload_sources() -> void:
	var data: PackedVector4Array = PackedVector4Array()
	data.resize(MAX_SOURCES)
	for i: int in mini(source_points.size(), MAX_SOURCES):
		data[i] = Vector4(source_points[i].x, source_points[i].y, source_radius, 1.0 / source_count)
	_rd.buffer_update(_sources_buf, 0, MAX_SOURCES * 16, data.to_byte_array())


func _on_stats_read(data: PackedByteArray) -> void:
	tick_read.emit.call_deferred(data.decode_u32(0) / 4.0, data.decode_u32(4) / 4.0,
		float(data.decode_u32(8)), data.decode_u32(12) / 4.0, data.decode_u32(16))


func _on_flamers_read(data: PackedByteArray) -> void:
	_apply_flamers.call_deferred(data.to_vector4_array())


func _apply_flamers(read: PackedVector4Array) -> void:
	# Only the same flamethrower (same spot) takes the GPU's HP: a slot refilled since this
	# read was taken keeps the CPU's value.
	for i: int in mini(read.size(), max_flamers):
		var same: bool = is_equal_approx(read[i].x, _flamers[i].x) and is_equal_approx(read[i].y, _flamers[i].y)
		if same and _flamers[i].w > 0.0:
			_flamers[i].w = read[i].w
	flamers_read.emit(_flamers)


func _report_gpu_time() -> void:
	if _rd == null:
		return
	var start_ns: int = -1
	var end_ns: int = -1
	for i: int in _rd.get_captured_timestamps_count():
		var timestamp_name: String = _rd.get_captured_timestamp_name(i)
		if timestamp_name == TIMESTAMP_START:
			start_ns = _rd.get_captured_timestamp_gpu_time(i)
		elif timestamp_name == TIMESTAMP_END:
			end_ns = _rd.get_captured_timestamp_gpu_time(i)
	if start_ns >= 0 and end_ns >= start_ns:
		gpu_time_measured.emit.call_deferred((end_ns - start_ns) / 1.0e6)


func _free_gpu() -> void:
	if _rd == null:
		return
	# Freeing the shader also frees its pipeline and uniform sets.
	if _shader.is_valid():
		_rd.free_rid(_shader)
	for rid: RID in _buffers + [_render_tex]:
		if rid.is_valid():
			_rd.free_rid(rid)


# --- Helpers -------------------------------------------------------------------

func _dispatch(list: int, uniform_set: RID, push: PackedByteArray, groups_x: int, groups_y: int) -> void:
	_rd.compute_list_bind_uniform_set(list, uniform_set, 0)
	_rd.compute_list_set_push_constant(list, push, push.size())
	_rd.compute_list_dispatch(list, groups_x, groups_y, 1)
	_rd.compute_list_add_barrier(list)


func _with_mode(push: PackedByteArray, mode: int) -> PackedByteArray:
	var copy: PackedByteArray = push.duplicate()
	copy.encode_s32(0, mode)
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
