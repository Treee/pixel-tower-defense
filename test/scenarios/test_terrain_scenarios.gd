extends ScenarioTest
## Terrain depth bench (user, 2026-12-23; DESIGN.md "Look and lighting", "Terrain depth"): one
## fixed piece of land with every kind of height change, screenshot at four times of day, so each
## change to the terrain look can be compared with the last. Looks are judged by eye from the
## screenshots in SHOTS_DIR.
##
## The land (world px, 256 px arena, the core in the middle on the lower plain):
## - an upper plain (HIGH levels) across the top and a lower plain (LOW) below, two tiers apart,
##   meeting along EDGE_Y:
##   - left of x 100 a sheer cliff (the whole drop in 2 px),
##   - x 100-166 a steep bank (the drop over 12 px),
##   - right of x 218 a cliff again;
## - a ramp: a tongue of land running down from the upper plain onto the lower one (x 172-212),
##   with a short steep shoulder on each side;
## - a round knoll on the lower plain (bottom left);
## - rolling hills (bottom right).
##
## Also here: sight across the cliff on the bench (turrets below see the upper plain poorly,
## turrets above see the lower one well), and the look's GPU cost and look on the real surface map.

const BENCH_ARENA: int = 256
## Heights in levels (TerrainSettings.TIER_LEVELS per tier): the plains sit in tiers 1 and 3.
const LOW: float = 4.0
const HIGH: float = 12.0
## Where the upper plain ends (world px).
const EDGE_Y: float = 72.0
## The ramp: its x range, how far down it runs and how wide its shoulders are (px).
const RAMP_LEFT: float = 172.0
const RAMP_RIGHT: float = 212.0
const RAMP_LENGTH: float = 56.0
const SHOULDER: float = 4.0
## The knoll: its middle, radius (px) and height (levels).
const KNOLL_AT: Vector2 = Vector2(60.0, 190.0)
const KNOLL_RADIUS: float = 30.0
const KNOLL_HEIGHT: float = 6.0
## The rolling hills: where they start (px), their height (levels) and how far apart (px).
const HILLS_FROM: Vector2 = Vector2(130.0, 155.0)
const HILLS_HEIGHT: float = 6.0
const HILLS_SPACING: Vector2 = Vector2(48.0, 40.0)
## Times of day to screenshot (DayCycle.time_of_day): morning, noon, evening, night.
const TIMES: Dictionary[String, float] = {"morning": 0.3, "noon": 0.5, "evening": 0.7, "night": 0.9}
## The close-up's middle (world px) and how many px it shows each way.
const CLOSE_UP: Vector2 = Vector2(200.0, 96.0)
const CLOSE_UP_RADIUS: float = 48.0
## Sight across the sheer cliff (world px; the cliff drops from y 72 to 74 left of x 100): a gun
## on the lower plain 8 px below the edge and its target on the upper plain 4 px behind it, and a
## gun on the upper plain at the lip and its target out on the lower plain, 20 px away. (Eyes are
## 1 level up, so the lip hides the cliff's foot: from the lip the gun sees the lower plain from
## about 14 px out, from 3.5 px back only from about 26 px; measured 2026-12-23.)
const BELOW_GUN: Vector2 = Vector2(40.5, 80.5)
const BELOW_TARGET: Vector2 = Vector2(40.5, 68.5)
const ABOVE_GUN: Vector2 = Vector2(80.5, 70.5)
const ABOVE_TARGET: Vector2 = Vector2(80.5, 90.5)
## The light passes' GPU time with terrain depth may cost at most this much more than without it
## (ms a tick, full 1024² surface map). Wide: GPU timings vary run to run.
const DEPTH_BUDGET_MS: float = 1.5


## The bench's height at world pixel ([param x], [param y]), in levels.
static func bench_height(x: float, y: float) -> float:
	# The two plains and the drop between them, sharp or soft by where along the edge it is.
	var drop: float
	if x < 100.0 or x > 218.0:
		drop = clampf((y - EDGE_Y) / 2.0, 0.0, 1.0)
	else:
		drop = smoothstep(EDGE_Y - 6.0, EDGE_Y + 6.0, y)
	var h: float = lerpf(HIGH, LOW, drop)
	# The ramp: falls evenly from the upper plain to the lower one; its sides fall off steeply.
	var ramp: float = lerpf(HIGH, LOW, clampf((y - EDGE_Y) / RAMP_LENGTH, 0.0, 1.0))
	var outside: float = maxf(RAMP_LEFT - x, x - RAMP_RIGHT)
	var across: float = 1.0 - clampf(outside / SHOULDER, 0.0, 1.0)
	h = maxf(h, lerpf(LOW, ramp, across))
	# The knoll: a smooth dome.
	var d: float = Vector2(x, y).distance_to(KNOLL_AT)
	if d < KNOLL_RADIUS:
		h += KNOLL_HEIGHT * (0.5 + 0.5 * cos(PI * d / KNOLL_RADIUS))
	# Rolling hills, faded in from their corner.
	var fade: float = smoothstep(HILLS_FROM.x, HILLS_FROM.x + 25.0, x) * smoothstep(HILLS_FROM.y, HILLS_FROM.y + 25.0, y)
	var wave: float = 0.5 - 0.25 * (cos(TAU * x / HILLS_SPACING.x) + cos(TAU * y / HILLS_SPACING.y))
	h += HILLS_HEIGHT * wave * fade
	return h


## The bench as the rg32f height image GpuWorld.debug_set_heights takes, for a world [param size] px square.
static func bench_heights(size: int, dig_limit: float) -> PackedByteArray:
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(size * size * 8)
	for y: int in size:
		for x: int in size:
			var h: float = bench_height(x + 0.5, y + 0.5)
			var at: int = (y * size + x) * 8
			bytes.encode_float(at, h)
			bytes.encode_float(at + 4, maxf(h - dig_limit, 0.0))
	return bytes


## Shows the light of [param time] (DayCycle.time_of_day) at once and holds it there.
func _set_time_of_day(time: float) -> void:
	main.day_cycle.set_process(false)
	main.day_cycle.time_of_day = time
	world.set_light(main.day_cycle.light_direction(time), main.day_cycle.light_color(time),
		main.day_cycle.ambient(time), main.day_cycle.glow(time), main.day_cycle.night_share(time))


# Starts a game on the bench's land (lighting stays as start_game left it: off).
func _start_bench() -> void:
	arena = BENCH_ARENA
	await start_game()
	# The blank arena's terrain has no hills (hill_height 0), which the ground tint divides by:
	# give it the surface world's 16 levels, on a copy so other tests keep the blank one.
	var terrain: TerrainSettings = world.terrain.duplicate() as TerrainSettings
	terrain.hill_height = TerrainSettings.new().hill_height
	world.terrain = terrain
	world.debug_set_heights(bench_heights(world_px, terrain.dig_limit))


func test_terrain_look_bench() -> void:
	await _start_bench()
	# As the player sees it, minus what changes between runs or hides the ground.
	world.lighting = true
	main.post_fx.visible = true
	world.fog_of_war = false
	world.cloud_shadows = 0.0
	look_at(Vector2.ZERO, world_px * 0.5)
	await run_for(0.3)
	for label: String in TIMES:
		_set_time_of_day(TIMES[label])
		await run_for(0.1)
		await snap("lit_" + label)
	# Close up on the ramp, its shoulders and the cliff beside it, about as near as play zooms.
	look_at(CLOSE_UP - Vector2(world_px, world_px) * 0.5, CLOSE_UP_RADIUS)
	for label: String in ["morning", "noon"]:
		_set_time_of_day(TIMES[label])
		await run_for(0.1)
		await snap("close_" + label)
	look_at(Vector2.ZERO, world_px * 0.5)
	world.lighting = false
	_set_time_of_day(TIMES["noon"])
	await run_for(0.1)
	await snap("unlit")
	pass_test("screenshots saved for a look by eye")


# A finished gun at bench point [param at] (world px) with a full magazine, handed in directly
# (no network reaches out here; ~40 shots, enough for the few seconds each check runs).
func _gun_at(at: Vector2) -> int:
	var slot: int = place_built(at - core_at, BuildingCatalog.GUN)
	assert_ne(slot, BuildingLayout.NO_BUILDING, "a gun fits at %s" % at)
	world.add_ammo(slot, 1.0e6)
	return slot


# Follows the still target at bench point [param at] for [param seconds] and returns how many
# hits it took.
func _hits_on(at: Vector2, seconds: float) -> int:
	assert_true(await follow_enemy(at - core_at), "the target at %s is in sight of the probe" % at)
	await run_for(seconds)
	assert_almost_eq(followed_positions[0], at, Vector2.ONE, "followed the target at %s" % at)
	return followed_hits().size()


func test_sight_across_the_cliff() -> void:
	await _start_bench()
	world.fog_of_war = false # Sight lines only, not what the buildings have explored.
	_gun_at(BELOW_GUN)
	_gun_at(ABOVE_GUN)
	await spawn_still(enemy(), BELOW_TARGET - core_at, 400)
	await spawn_still(enemy(), ABOVE_TARGET - core_at, 400)
	var below_hits: int = await _hits_on(BELOW_TARGET, 3.0)
	var above_hits: int = await _hits_on(ABOVE_TARGET, 3.0)
	# The same shot with sight lines off: only the cliff stood in the way.
	world.line_of_sight = false
	var blind_hits: int = await _hits_on(BELOW_TARGET, 3.0)
	gut.p("hits in 3 s: from below %d, from above %d, from below with sight off %d" % [below_hits, above_hits, blind_hits])
	assert_eq(below_hits, 0, "the cliff's edge hides the upper plain from the gun below")
	assert_gt(above_hits, 0, "the gun above sees out over the lower plain")
	assert_gt(blind_hits, 0, "with sight lines off the gun below does reach the target")


func test_terrain_depth_on_the_surface_map() -> void:
	arena = 0
	await start_game(false) # main.tscn's surface world, full size.
	world.lighting = true
	main.post_fx.visible = true
	world.fog_of_war = false
	world.cloud_shadows = 0.0
	world.time_passes = true
	_set_time_of_day(TIMES["morning"])
	var light_ms: Dictionary[bool, float] = {}
	for depth: bool in [false, true]:
		world.terrain_depth = depth
		world.pass_ms.erase("light")
		await run_for(2.0) # pass_ms averages over about a second.
		light_ms[depth] = world.pass_ms.get("light", -1.0)
	gut.p("light passes (light map + light), full surface map: %.2f ms a tick with terrain depth, %.2f without"
		% [light_ms[true], light_ms[false]])
	assert_gt(light_ms[false], 0.0, "the light passes were timed")
	assert_lt(light_ms[true] - light_ms[false], DEPTH_BUDGET_MS, "terrain depth costs under the budget")
	world.time_passes = false
	# The look on the real map: the whole of it, then round the core about as near as play zooms.
	look_at(Vector2.ZERO, world_px * 0.5)
	await run_for(0.1)
	await snap("surface_morning")
	look_at(Vector2.ZERO, 96.0)
	for label: String in ["morning", "noon"]:
		_set_time_of_day(TIMES[label])
		await run_for(0.1)
		await snap("surface_close_" + label)
	world.terrain_depth = false
	await run_for(0.1)
	await snap("surface_close_noon_flat")

