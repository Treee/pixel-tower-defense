class_name HordeLayer
extends RefCounted
## The pixel horde inside GpuWorld (docs/pixel_horde_plan.md): every world pixel holds a stack
## of enemies of one kind, which flows toward the core down the game's flow field. GpuWorld
## owns one when [member GpuWorld.pixel_horde] is on and calls it from the render thread: it
## holds the horde's buffers and pipeline and records its passes into GpuWorld's compute list.
## Phase A: moving, blocking, biting buildings, hitting the core, drawing. Phase B: a damage
## buffer the turrets and bullets hit (horde_hit.glslinc), turned into kills at the start of each
## tick with the top enemy's wound carrying over; a kind table (HP, resist, worth); targeting
## bins turrets aim with. Phase C: ground statuses and pushes, [constant STATUS_WORDS] per pixel
## (horde_common.glslinc), raised by hitters and ticked down by the damage pass. Phase E: element
## kinds (kind = element id) with their own caps and colors; their kills set off the element's death
## effect by chance, frost stacks chill buildings (element_effects.glslinc). Diggers (kind 5) follow
## their own field, where rock and buildings cost little more than open ground, and dig through what
## is in their way, faster the more of them are in the stack. Flyers (kind 6) fly: their own field
## (only rock blocks it), over walls and buildings, buzzing and clumping into flocks.
## Layers (user, 2026-12-21): the cells, damage and statuses hold one map-sized slice per layer
## ([constant LAYERS]: ground, air, underground), so flyers pass over walkers. Diggers spawn
## underground, tunnel hidden and out of reach, and surface near the player's buildings.

const SHADER: RDShaderFile = preload("res://prototype/perf/shaders/horde.glsl")
const MODE_SPAWN: int = 0
const MODE_PROPOSE: int = 1
const MODE_ACCEPT: int = 2
const MODE_APPLY: int = 3
const MODE_RENDER: int = 4
const MODE_DAMAGE: int = 5
const MODE_SPAWN_AREA: int = 6
const MODE_SURFACE: int = 7
## Layers (HL_* in horde_common.glslinc): each holds a map-sized slice of cells, damage, statuses.
const LAYERS: int = 3
const LAYER_GROUND: int = 0
const LAYER_AIR: int = 1
const LAYER_UNDER: int = 2
## Counters per tick: alive, reached the core, spawned, killed.
const STATS_WORDS: int = 4
## Spawn rings one tick takes at most (each has an open pixel counter after the counters); more
## wait for the next tick.
const MAX_SPAWN_RINGS: int = 32
## Ticks the passes keep running after the last spawn before a zero "alive" count may stop
## them (the readback runs a frame or two behind).
const SPAWN_GRACE_TICKS: int = 10
## Horde kinds in the table (HORDE_KINDS in horde_common.glslinc), and one record's size.
const KINDS: int = 16
const KIND_BYTES: int = 48
## Targeting bin side in pixels (HORDE_BIN).
const BIN_PX: int = 16
## Wound steps per HP share (the cell's top 16 bits).
const WOUND_STEPS: int = 65536
## Plain enemies (HK_PLAIN). The element walkers' kinds are their ElementCatalog ids
## (FIRE 1 .. ACID 4): [method kind_for].
const KIND_PLAIN: int = 0
## Diggers (HK_DIGGER): plain 1 px diggers.
const KIND_DIGGER: int = 5
## Flyers (HK_FLYER): plain 2 px flyers, one pixel in the horde.
const KIND_FLYER: int = 6
## Horde kinds in use: plain, the four element walkers, diggers, flyers.
const KINDS_USED: int = 7
## The most enemies of a kind one pixel holds (user, 2026-12-21): plain 255, element kinds 32,
## diggers 16, flyers 64.
const PLAIN_CAP: int = 255
const ELEMENT_CAP: int = 32
const DIGGER_CAP: int = 16
const FLYER_CAP: int = 64
## Diggers' color: violet, apart from the brown rock they dig in and the element colors.
const DIGGER_COLOR: Color = Color(0.72, 0.42, 1.0)
## Flyers' color: rose pink (user, 2026-12-21: the old pale teal sat too close to the core and the walkers).
const FLYER_COLOR: Color = Color(1.0, 0.45, 0.68)
## Ground status words per pixel (HORDE_STATUS_WORDS): status k is byte k % 4 of word k / 4, in
## ticks; word 1 bytes 2-3 hold a push.
const STATUS_WORDS: int = 2
## A push in word 1 (HPUSH_SHIFT, HPUSH_STRONG): ticks in bits 16-23, direction 24-26, strong 27.
const PUSH_SHIFT: int = 16
const PUSH_STRONG: int = 8
## Looks of the dense part (user, 2026-12-21: wants to see both before deciding).
enum Look { SMOOTH, TEXTURED }

## Enemies to add round a spot: a ring (a full disk when [member inner] is 0) whose open pixels
## share [member count].
class SpawnRing:
	var at: Vector2
	var radius: float
	var inner: float
	var count: int
	var kind: int
	## The narrowest the ring may be (see [method band]).
	var least: float

	func _init(center: Vector2, outer: float, inside: float, how_many: int, horde_kind: int = KIND_PLAIN,
			least_width: float = 2.0) -> void:
		at = center
		radius = outer
		inner = inside
		count = how_many
		kind = horde_kind
		least = least_width


## The knobs, copied into each tick's push (GpuWorld sets them from its exports).
class Settings:
	var max_stack: int = 255
	var move_chance: float = 0.6
	var move_share: float = 0.25
	var crowd: float = 2.0
	var jitter: float = 0.6
	var salvage_scale: float = 1.0
	var ore_drop_scale: float = 1.0
	var look: Look = Look.SMOOTH

var _rd: RenderingDevice
var _size: int = 0
var _shader: RID
var _pipeline: RID
var _set: RID
var _cells: RID
var _stats: RID
var _damage: RID
var _kinds: RID
var _bins: RID
var _status: RID
var _buffers: Array[RID] = []


## Render thread: makes the buffers and the uniform set over GpuWorld's textures and buffers.
## Call [method make_buffers] first: GpuWorld binds the cells, damage, kinds and bins into the
## turrets and bullets passes too.
func init(world: RID, dist: RID, color: RID, height: RID, vis: RID, occupancy: RID, turrets: RID,
		building_damage: RID, world_stats: RID, blasts: RID, xp_gain: RID, building_status: RID,
		dig_dist: RID, fly_dist: RID) -> void:
	var spirv: RDShaderSPIRV = SHADER.get_spirv()
	if spirv.compile_error_compute != "":
		push_error("horde.glsl: %s" % spirv.compile_error_compute)
		return
	_shader = _rd.shader_create_from_spirv(spirv)
	_pipeline = _rd.compute_pipeline_create(_shader)
	var cells_count: int = _size * _size * LAYERS
	var intent: RID = _zero_buffer(cells_count * 4)
	var accepted: RID = _zero_buffer(cells_count * 4)
	_buffers.append_array([intent, accepted])
	_set = _rd.uniform_set_create([
		_image(0, world), _image(1, dist), _image(2, color), _image(3, height), _image(4, vis),
		_image(5, occupancy), _buffer(6, turrets), _buffer(7, building_damage), _buffer(8, world_stats),
		_buffer(9, _cells), _buffer(10, intent), _buffer(11, accepted), _buffer(12, _stats),
		_buffer(13, _damage), _buffer(14, _kinds), _buffer(15, _bins), _buffer(16, blasts), _buffer(17, xp_gain),
		_buffer(18, _status), _buffer(19, building_status), _image(20, dig_dist),
		_image(21, fly_dist),
	] as Array[RDUniform], _shader, 0)


## Render thread: the buffers other passes share (cells, damage, kinds, bins, ground statuses)
## and the counters.
## With [param size] 0 they are tiny stand-ins, so the turrets and bullets passes can bind them
## while the horde is off.
func make_buffers(rd: RenderingDevice, size: int) -> void:
	_rd = rd
	_size = size
	var pixels: int = maxi(size * size * LAYERS, 4)
	_cells = _zero_buffer(pixels * 4)
	_damage = _zero_buffer(pixels * 4)
	_kinds = _zero_buffer(KINDS * KIND_BYTES)
	_bins = _zero_buffer(maxi(bin_words(size), 4) * 4)
	_stats = _zero_buffer((STATS_WORDS + MAX_SPAWN_RINGS) * 4)
	_status = _zero_buffer(pixels * STATUS_WORDS * 4)
	_buffers = [_cells, _damage, _kinds, _bins, _stats, _status]


func cells_rid() -> RID:
	return _cells


func damage_rid() -> RID:
	return _damage


func kinds_rid() -> RID:
	return _kinds


func bins_rid() -> RID:
	return _bins


func status_rid() -> RID:
	return _status


## Render thread, outside a compute list: writes kind [param kind]'s record ([method kind_bytes]).
func set_kind(kind: int, bytes: PackedByteArray) -> void:
	if _kinds.is_valid() and kind >= 0 and kind < KINDS:
		_rd.buffer_update(_kinds, kind * KIND_BYTES, KIND_BYTES, bytes)


func is_ready() -> bool:
	return _pipeline.is_valid()


## Render thread, outside a compute list: every stack gone (new map, kill all).
func clear() -> void:
	if is_ready():
		var cells_count: int = _size * _size * LAYERS
		_rd.buffer_clear(_cells, 0, cells_count * 4)
		_rd.buffer_clear(_damage, 0, cells_count * 4)
		_rd.buffer_clear(_status, 0, cells_count * STATUS_WORDS * 4)


## Debugging only (stalls the GPU): the status words of [param area] (clipped to the map) in
## [param layer], STATUS_WORDS per pixel, row by row.
func debug_status(area: Rect2i, layer: int = LAYER_GROUND) -> PackedInt32Array:
	var words: PackedInt32Array = PackedInt32Array()
	var clipped: Rect2i = area.intersection(Rect2i(0, 0, _size, _size))
	if not is_ready() or not clipped.has_area():
		return words
	var row_bytes: int = clipped.size.x * STATUS_WORDS * 4
	for y: int in range(clipped.position.y, clipped.end.y):
		var offset: int = (layer * _size * _size + y * _size + clipped.position.x) * STATUS_WORDS * 4
		words.append_array(_rd.buffer_get_data(_status, offset, row_bytes).to_int32_array())
	return words


## Render thread, outside a compute list, debugging only: every pixel of [param area] gets status
## [param status] (ST_* order, StatusCatalog) for [param ticks] ticks.
func debug_set_status(area: Rect2i, status: int, ticks: int) -> void:
	if status < 0 or status >= STATUS_WORDS * 4:
		return
	var shift: int = (status % 4) * 8
	_debug_edit_status(area, func(_pixel: Vector2i, words: PackedInt32Array, at: int) -> void:
		var w: int = at + (status >> 2)
		words[w] = (words[w] & ~(0xFF << shift)) | (clampi(ticks, 0, 255) << shift))


## Render thread, outside a compute list, debugging only: a shockwave like a Charge's
## (turrets.glsl): every pixel within [param radius] of [param center] pushes outward, strongly,
## for [param ticks] ticks.
func debug_push(center: Vector2i, radius: int, ticks: int) -> void:
	var area: Rect2i = Rect2i(center - Vector2i(radius, radius), Vector2i(radius, radius) * 2 + Vector2i.ONE)
	_debug_edit_status(area, func(pixel: Vector2i, words: PackedInt32Array, at: int) -> void:
		var off: Vector2i = pixel - center
		if off == Vector2i.ZERO or off.length_squared() > radius * radius:
			return
		var dir: int = (roundi(atan2(off.y, off.x) / (PI / 4.0)) + 8) & 7
		var push: int = (clampi(ticks, 0, 255) | ((dir | PUSH_STRONG) << 8)) << PUSH_SHIFT
		words[at + 1] = (words[at + 1] & 0xFFFF) | push)


# Reads the status words of [param area], calls [param edit] (pixel, words, index of the pixel's
# first word) for each pixel and writes them back.
func _debug_edit_status(area: Rect2i, edit: Callable) -> void:
	var clipped: Rect2i = area.intersection(Rect2i(0, 0, _size, _size))
	var words: PackedInt32Array = debug_status(clipped)
	if words.is_empty():
		return
	for y: int in clipped.size.y:
		for x: int in clipped.size.x:
			edit.call(clipped.position + Vector2i(x, y), words, (y * clipped.size.x + x) * STATUS_WORDS)
	var row_words: int = clipped.size.x * STATUS_WORDS
	for y: int in clipped.size.y:
		var bytes: PackedByteArray = words.slice(y * row_words, (y + 1) * row_words).to_byte_array()
		var offset: int = ((clipped.position.y + y) * _size + clipped.position.x) * STATUS_WORDS * 4
		_rd.buffer_update(_status, offset, bytes.size(), bytes)


## Render thread, outside a compute list: zeroes this tick's counters and, with
## [param bins], the targeting bins (refilled by the apply pass; empty when the passes don't run).
## Paused frames keep the bins: nothing moves, and the render pass finds hidden diggers by them.
func clear_stats(bins: bool = true) -> void:
	if is_ready():
		_rd.buffer_clear(_stats, 0, (STATS_WORDS + MAX_SPAWN_RINGS) * 4)
		if bins:
			_rd.buffer_clear(_bins, 0, bin_words(_size) * 4)


## Render thread: records one tick into [param list]. [param spawns] holds at most
## MAX_SPAWN_RINGS rings; [param simulate] false (paused) only draws the stacks where they are.
func record(list: int, settings: Settings, flow_size: int, cell_px: int, frame: int, dt: float,
		buildings_block: bool, spawns: Array[SpawnRing], simulate: bool) -> void:
	if not is_ready():
		return
	var groups: int = ceili(_size / 8.0)
	var base: PackedByteArray = _push([
		_size, _size, flow_size, flow_size,
		cell_px, 0, frame, dt,
		settings.max_stack, settings.move_chance, settings.move_share, settings.crowd,
		settings.jitter, int(buildings_block), settings.salvage_scale, settings.ore_drop_scale,
		0.0, 0.0, 0.0, 0,
		int(settings.look), 0, 0, 0,
	])
	_rd.compute_list_bind_compute_pipeline(list, _pipeline)
	_rd.compute_list_bind_uniform_set(list, _set, 0)
	if simulate:
		# Last tick's hits become kills before anyone moves (the turrets aimed at these spots).
		_dispatch(list, _with_mode(base, MODE_DAMAGE), groups, groups, LAYERS)
		# Each ring counts the pixels open to its kind, then shares its enemies over them, one ring
		# after another (rings of two kinds round one nest don't count each other's pixels).
		for slot: int in mini(spawns.size(), MAX_SPAWN_RINGS):
			for mode: int in [MODE_SPAWN_AREA, MODE_SPAWN]:
				var ring: SpawnRing = spawns[slot]
				var push: PackedByteArray = _with_mode(base, mode)
				push.encode_float(64, ring.at.x)
				push.encode_float(68, ring.at.y)
				push.encode_float(72, ring.radius)
				push.encode_s32(76, ring.count)
				push.encode_float(84, ring.inner)
				push.encode_s32(88, slot)
				push.encode_s32(92, ring.kind)
				var side: int = ceili((ring.radius * 2.0 + 2.0) / 8.0)
				_dispatch(list, push, side, side)
		for mode: int in [MODE_PROPOSE, MODE_ACCEPT, MODE_APPLY]:
			_dispatch(list, _with_mode(base, mode), groups, groups, LAYERS)
		# Hidden diggers near the player's buildings come up onto the ground.
		_dispatch(list, _with_mode(base, MODE_SURFACE), groups, groups)
	# One pass draws every layer (the air on top).
	_dispatch(list, _with_mode(base, MODE_RENDER), groups, groups)


## Render thread, after the compute list: reads this tick's counters back without stalling;
## [param done] gets (alive, reached core, spawned, killed).
func read_stats(done: Callable) -> void:
	if is_ready():
		_rd.buffer_get_data_async(_stats, func(data: PackedByteArray) -> void:
			if done.is_valid(): # The world may be gone by the time the GPU answers.
				done.call(data.decode_u32(0), data.decode_u32(4), data.decode_u32(8), data.decode_u32(12)), 0, STATS_WORDS * 4)


## Render thread, debugging only (stalls the GPU): every cell, one uint per pixel, layer after
## layer (ground, air, underground).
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


## Words in the targeting bins buffer of a [param size] world: per layer, counts then front pixels.
static func bin_words(size: int) -> int:
	var side: int = ceili(size / float(BIN_PX))
	return side * side * 2 * LAYERS


## The layer horde kind [param kind] spawns in (hspawn_layer in horde_common.glslinc): flyers in
## the air, diggers underground, the rest on the ground.
static func spawn_layer(kind: int) -> int:
	if kind == KIND_FLYER:
		return LAYER_AIR
	return LAYER_UNDER if kind == KIND_DIGGER else LAYER_GROUND


## The horde kind [param variant] comes as: a flyer, a digger, or its element (plain 0, FIRE 1 .. ACID 4).
static func kind_for(variant: EnemyVariant) -> int:
	if variant == null:
		return KIND_PLAIN
	if variant.kind == EnemyCatalog.FLYER:
		return KIND_FLYER
	return KIND_DIGGER if variant.kind == EnemyCatalog.DIGGER else variant.element


## The most enemies of horde kind [param kind] one pixel holds.
static func cap_of(kind: int) -> int:
	if kind == KIND_DIGGER:
		return DIGGER_CAP
	if kind == KIND_FLYER:
		return FLYER_CAP
	return PLAIN_CAP if kind == KIND_PLAIN else ELEMENT_CAP


## Horde kind [param kind]'s color: its element's, saturated so a thin stream still reads (the
## agents' blend with the Swarm's red came out muddy for frost and electric). Plain is drawn pale
## grey in the shader.
static func kind_color(kind: int) -> Color:
	if kind == KIND_DIGGER:
		return DIGGER_COLOR
	if kind == KIND_FLYER:
		return FLYER_COLOR
	var element: Color = ElementCatalog.COLORS[clampi(kind, 0, ElementCatalog.COLORS.size() - 1)]
	return Color.from_hsv(element.h, maxf(element.s, 0.75), element.v) if kind != KIND_PLAIN else element


## One kind's record for the table (HordeKind in horde_common.glslinc): [param variant] at the
## wave's [param hp_scale].
static func kind_bytes(variant: EnemyVariant, hp_scale: float) -> PackedByteArray:
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(KIND_BYTES)
	var resist: Vector4 = variant.resist()
	for i: int in 4:
		bytes.encode_float(i * 4, resist[i])
	bytes.encode_float(16, variant.max_hp(hp_scale))
	bytes.encode_float(20, variant.fire_damage())
	bytes.encode_float(24, variant.worth(hp_scale))
	bytes.encode_float(28, variant.ore_drop())
	bytes.encode_u32(32, variant.core_damage())
	bytes.encode_float(36, variant.bite(hp_scale))
	bytes.encode_u32(40, cap_of(kind_for(variant)))
	var color: Color = kind_color(kind_for(variant))
	bytes.encode_u32(44, color.r8 | (color.g8 << 8) | (color.b8 << 16) | (color.a8 << 24))
	return bytes


# --- Cell maths, mirrored from horde_common.glslinc and horde.glsl (unit tested) ---------------

static func make_stack(count: int, group: int, wound: int) -> int:
	return 0 if count <= 0 else (mini(count, 255) | (group << 8) | (wound << 16))


static func count_of(cell: int) -> int:
	return cell & 0xFF


static func group_of(cell: int) -> int:
	return (cell >> 8) & 0xFF


static func wound_of(cell: int) -> int:
	return (cell >> 16) & 0xFFFF


## What [param damage] (HP) does to a stack: the top enemy's wound plus the damage kills one
## enemy per [param hp] it covers, the rest wounds the next one. Returns (new cell, killed); the
## same maths as take_damage in horde.glsl.
static func take_damage(cell: int, damage: float, hp: float) -> Vector2i:
	var n: int = count_of(cell)
	if n == 0 or damage <= 0.0:
		return Vector2i(cell, 0)
	hp = maxf(hp, 1.0e-3)
	var total: float = float(wound_of(cell)) / WOUND_STEPS * hp + damage
	var killed: int = int(minf(floorf(total / hp), n))
	var left: int = n - killed
	var wound: int = int(clampf((total - killed * hp) / hp, 0.0, 0.99998) * WOUND_STEPS) if left > 0 else 0
	return Vector2i(make_stack(left, group_of(cell), wound), killed)


## Rings of different kinds round one spot in one tick would fight over the same pixels (the first
## fills nearly all of them and the next loses what doesn't fit), so each later ring there becomes a
## band starting where the earlier ones end, sized for its count at its kind's cap (at most
## [param max_stack]). Changes [param rings] in place, in order.
static func band(rings: Array[SpawnRing], max_stack: int) -> void:
	var outer_at: Dictionary[Vector2, float] = {}
	for ring: SpawnRing in rings:
		if outer_at.has(ring.at):
			ring.inner = outer_at[ring.at]
			ring.radius = ring_radius(ring.inner, ring.least, ring.count, mini(max_stack, cap_of(ring.kind)))
		outer_at[ring.at] = maxf(outer_at.get(ring.at, 0.0), ring.radius)


## Radius of a spawn disk for [param count] enemies: about half full at [param max_stack].
static func spawn_radius(count: int, max_stack: int) -> float:
	return maxf(2.0, sqrt(count / (maxf(max_stack, 1.0) * 0.5) / PI))


## Outer radius of a spawn ring from [param inner] for [param count] enemies: at least
## [param least] wide, wider when the ring would be more than half full at [param max_stack].
static func ring_radius(inner: float, least: float, count: int, max_stack: int) -> float:
	var area: float = count / (maxf(max_stack, 1.0) * 0.5)
	return maxf(inner + least, sqrt(inner * inner + area / PI))


# --- Helpers -------------------------------------------------------------------

func _dispatch(list: int, push: PackedByteArray, groups_x: int, groups_y: int, groups_z: int = 1) -> void:
	_rd.compute_list_set_push_constant(list, push, push.size())
	_rd.compute_list_dispatch(list, groups_x, groups_y, groups_z)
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
