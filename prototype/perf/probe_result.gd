class_name ProbeResult
extends RefCounted
## What the world probe (shaders/probe.glsl) found under the cursor: the world cell there and
## the nearest visible enemy, plus the enemy being followed (a clicked enemy card). Decoded from
## the probe's result words; GpuWorld emits one with probe_read. Also the nearest visible pixel
## horde stack.

## Visibility bits of a cell (fog_sight.glsl): seen now, seen at some point.
const VIS_SEEN: int = 1
const VIS_EXPLORED: int = 2
## Seen at some point, by the fog's memory (VIS_REMEMBERED in probe.glsl).
const VIS_REMEMBERED: int = 4
## Result layout, in 4-byte words (probe.glsl).
const WORDS: int = 28
const HOVERED_AT: int = 3
const FOLLOWED_AT: int = 13
const STACK_AT: int = 23
const TOO_HIGH_AT: int = 27


## One enemy as the agents buffer holds it.
class Enemy:
	var index: int = -1
	var position: Vector2 = Vector2.ZERO
	var hp: float = 0.0
	var kind: int = 0
	var agent_seed: int = 0
	## Its slot in the variant table (GpuWorld.variant_in_slot gives what it is).
	var variant_slot: int = 0
	## Its statuses now: bit k = StatusCatalog id k.
	var statuses: int = 0

	func has_status(status: int) -> bool:
		return statuses & (1 << status) != 0

	func is_alive() -> bool:
		return hp > 0.0


## A pixel horde stack: how many enemies of which horde kind stand on one pixel.
class Stack:
	var pixel: Vector2i = Vector2i.ZERO
	var count: int = 0
	## HordeLayer kind (GpuWorld.horde_kind_variant gives what it is).
	var kind: int = 0
	## The top enemy's damage taken, as a share of its HP (0 to 1).
	var wound: float = 0.0
	## Its ground's statuses: bit k = StatusCatalog id k.
	var statuses: int = 0


## Where the probe looked, in world pixels.
var at: Vector2 = Vector2.ZERO
## The world cell there: material id and its life byte (a debris pile's units).
var material: int = PixelMaterial.EMPTY
var life: int = 0
## Stone's hardness (PixelMaterial.HARD_*); HARD_STONE for anything else.
var hardness: int = PixelMaterial.HARD_STONE
var visibility: int = 0
## Marked rock in range of a turret, but on ground too high for every turret in range to dig.
var too_high: bool = false
## The nearest visible enemy to the point, or null.
var hovered: Enemy
## The nearest visible horde stack to the point, or null.
var stack: Stack
## The followed enemy as it is now (null when nothing is followed).
var followed: Enemy
## The agent index this probe was asked to follow (-1 = none). A result already on its way
## when the player clicked an enemy was asked for nothing: it says nothing about that enemy.
var follow_asked: int = -1


## Decodes [param data] (the probe buffer) for a probe at [param probe_at].
static func decode(data: PackedByteArray, probe_at: Vector2) -> ProbeResult:
	var result: ProbeResult = ProbeResult.new()
	result.at = probe_at
	if data.size() < WORDS * 4:
		return result
	var cell: int = data.decode_u32(4)
	result.material = cell & 0xFF
	result.life = (cell >> 8) & 0xFF
	result.hardness = PixelMaterial.hardness_of(cell)
	result.visibility = data.decode_u32(8)
	result.hovered = _enemy(data, HOVERED_AT)
	result.followed = _enemy(data, FOLLOWED_AT)
	result.stack = _stack(data)
	result.too_high = data.decode_u32(TOO_HIGH_AT * 4) != 0
	return result


static func _stack(data: PackedByteArray) -> Stack:
	var cell: int = data.decode_u32(STACK_AT * 4)
	if HordeLayer.count_of(cell) == 0:
		return null
	var stack: Stack = Stack.new()
	stack.count = HordeLayer.count_of(cell)
	stack.kind = HordeLayer.group_of(cell) & 0xF
	stack.wound = HordeLayer.wound_of(cell) / float(HordeLayer.WOUND_STEPS)
	var pixel: int = data.decode_u32((STACK_AT + 1) * 4)
	stack.pixel = Vector2i(pixel & 0xFFFF, pixel >> 16)
	stack.statuses = data.decode_u32((STACK_AT + 2) * 4)
	return stack


static func _enemy(data: PackedByteArray, word: int) -> Enemy:
	var index: int = data.decode_u32(word * 4) - 1
	if index < 0:
		return null
	var base: int = (word + 1) * 4
	var enemy: Enemy = Enemy.new()
	enemy.index = index
	enemy.position = Vector2(data.decode_float(base), data.decode_float(base + 4))
	enemy.hp = data.decode_float(base + 16)
	enemy.kind = data.decode_u32(base + 20)
	enemy.agent_seed = data.decode_u32(base + 24)
	enemy.variant_slot = data.decode_u32(base + 28)
	enemy.statuses = data.decode_u32(base + 32)
	return enemy


## Whether the cell is in sight now (fog hides what is under it otherwise).
func is_seen() -> bool:
	return visibility & VIS_SEEN != 0


## Whether the cell was ever seen (its material is known, as last seen).
func is_explored() -> bool:
	return visibility & (VIS_SEEN | VIS_EXPLORED) != 0


## Whether the player ever had the cell in sight, now or before. False is ground that undiscovered
## black hides (#50).
func is_discovered() -> bool:
	return visibility & (VIS_SEEN | VIS_REMEMBERED) != 0


## Units in a debris pile here (rubble or ore bits; a pile's life byte, at least 1).
func pile_units() -> int:
	return maxi(life, 1) if PixelMaterial.is_debris(material) else 0
