class_name WorldMasks
extends RefCounted
## The world's masks on the CPU (user, 2026-12-16): one byte per world pixel, each bit the
## answer to one question about that pixel, worked out on the GPU (shaders/masks.glsl) about
## once a second and read back (GpuWorld.masks_read). Game logic asks with one byte read
## instead of scanning pixels. A mask may be a second old: use it to filter candidates, and
## check the spot finally chosen the exact way where being wrong matters.
## Main owns one and hands it to whoever checks placement (BuildController, BotPlayer).

## A building centered here would stand on rock (stone, ore, walls, bedrock, the core) or
## partly off the map. Mirrors MASK_BODY_ON_ROCK in masks.glsl.
const BODY_ON_ROCK: int = 1
## The pixel itself is solid (rock, walls, the core): noise is damped here (NoiseMap).
## Mirrors MASK_SOLID in masks.glsl.
const SOLID: int = 2
## A building centered here would cover part of a vent. Mirrors MASK_BODY_ON_VENT.
const BODY_ON_VENT: int = 4
## The pixel itself is a vent (no walls on it). Mirrors MASK_VENT.
const VENT: int = 8
## The pixel is an open vent's middle, where an extractor stands. Mirrors MASK_VENT_MIDDLE.
const VENT_MIDDLE: int = 16
## With VENT_MIDDLE: the vent leaks explosive gas (else poison). Mirrors MASK_VENT_EXPLOSIVE.
const VENT_EXPLOSIVE: int = 32
## The pixel was in sight at some point. Mirrors MASK_EXPLORED.
const EXPLORED: int = 64
## Any reason in the ground why a building can't be centered here.
const BLOCKS_BUILDING: int = BODY_ON_ROCK | BODY_ON_VENT

var size: int = 0
var bytes: PackedByteArray = PackedByteArray()
## Counts the readbacks taken, so callers can tell a fresh picture from the one they saw.
var version: int = 0


func _init(world_size: int = 0) -> void:
	size = world_size


## Takes a readback (size × size bytes).
func update(data: PackedByteArray) -> void:
	if data.size() < size * size:
		return
	bytes = data
	version += 1


## Whether there is a picture yet (none in unit tests unless one is made).
func is_ready() -> bool:
	return size > 0 and bytes.size() >= size * size


## Whether [param bit] (or any of several, or-ed together) is set at [param at] (a world position); off the map every bit is set.
func has(at: Vector2, bit: int) -> bool:
	var x: int = floori(at.x)
	var y: int = floori(at.y)
	if x < 0 or y < 0 or x >= size or y >= size:
		return true
	return bytes[y * size + x] & bit != 0


## The gas (VentSpot.Gas) of the vent whose middle pixel is [param at], or VentSpot.NONE.
func vent_gas(at: Vector2) -> int:
	if not is_ready() or not Rect2(0, 0, size, size).has_point(at) or not has(at, VENT_MIDDLE):
		return VentSpot.NONE
	return VentSpot.Gas.EXPLOSIVE if has(at, VENT_EXPLOSIVE) else VentSpot.Gas.POISON


## The middle of the open vent nearest [param at], at most [param reach] px away on each axis, or
## Vector2.INF when there is none.
func vent_near(at: Vector2, reach: int) -> Vector2:
	var best: Vector2 = Vector2.INF
	var middle: Vector2 = at.floor() + Vector2(0.5, 0.5)
	for dy: int in range(-reach, reach + 1):
		for dx: int in range(-reach, reach + 1):
			var cell: Vector2 = middle + Vector2(dx, dy)
			if vent_gas(cell) != VentSpot.NONE and (best == Vector2.INF
					or at.distance_squared_to(cell) < at.distance_squared_to(best)):
				best = cell
	return best


## The same masks worked out on the CPU from a world image (4 bytes a pixel, material in the
## first), for unit tests; the game reads them from the GPU.
static func from_terrain(terrain: PackedByteArray, world_size: int) -> WorldMasks:
	var masks: WorldMasks = WorldMasks.new(world_size)
	var data: PackedByteArray = PackedByteArray()
	data.resize(world_size * world_size)
	var half: int = floori(BuildingLayout.BODY / 2.0)
	for y: int in world_size:
		for x: int in world_size:
			if PixelMaterial.is_solid(terrain[(y * world_size + x) * 4]):
				data[y * world_size + x] = BODY_ON_ROCK | SOLID
				continue
			var blocked: bool = false
			for dy: int in range(-half, half + 1):
				for dx: int in range(-half, half + 1):
					var qx: int = x + dx
					var qy: int = y + dy
					if qx < 0 or qy < 0 or qx >= world_size or qy >= world_size \
							or PixelMaterial.blocks_building(terrain[(qy * world_size + qx) * 4]):
						blocked = true
			if blocked:
				data[y * world_size + x] = BODY_ON_ROCK
	masks.update(data)
	return masks
