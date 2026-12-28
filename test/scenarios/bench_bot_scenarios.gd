extends ScenarioTest
## Whole bot runs in stream mode (issue #8), for what one playtest can't show: whether its digger
## plugs its own corridor, what den bosses bring and leave, whether prospecting starves home, and
## what the bot's rock search costs. One line a game minute, one "BOT RUN" line at the end; it
## judges nothing. Runs vary a lot, so compare several seeds:
##   .\test\scenarios\run_scenarios.ps1 -Bench -Select bench_bot -Test cave

const RUN_MINUTES: int = 25
const SPEED: float = 3.0
const SEEDS: Array[int] = [4242, 9218256, 1717]
## The corridor check looks this far (px) to each side of the corridor's middle line.
const CORRIDOR_SIDE: int = 14

var _dens_woken: int = 0
var _den_bosses_out: int = 0
var _den_bosses_killed: int = 0
var _den_bosses_at_core: int = 0
var _essence_dropped: int = 0
var _essence_got: int = 0
var _did: Dictionary[String, int] = {}
var _label: String = ""


func test_surface_runs() -> void:
	for map_seed: int in SEEDS:
		await _bot_run("surface", map_seed, false, true)
	pass_test("numbers only")


func test_cave_prospecting() -> void:
	for map_seed: int in SEEDS:
		await _bot_run("cave prospecting", map_seed, true, true)
	pass_test("numbers only")


func test_cave_staying_home() -> void:
	for map_seed: int in SEEDS:
		await _bot_run("cave no prospecting", map_seed, true, false)
	pass_test("numbers only")


func _bot_run(label: String, map_seed: int, cave_world: bool, prospect: bool) -> void:
	_label = "%s %d" % [label, map_seed]
	_dens_woken = 0
	_den_bosses_out = 0
	_den_bosses_killed = 0
	_den_bosses_at_core = 0
	_essence_dropped = 0
	_essence_got = 0
	_did.clear()
	arena = 0
	core_pickup = true
	var configure: Callable = Callable()
	if cave_world:
		configure = func(game: Main) -> void:
			(game.get_node("GpuWorld") as GpuWorld).terrain = CAVE_TERRAIN
	await start_game(false, true, configure, -1.0, map_seed, map_seed)
	Engine.max_fps = 0 # As fast as it goes: --fixed-fps keeps the game time right.
	var bot: BotPlayer = main.bot_player
	bot.prospect = prospect
	bot.status_changed.connect(_on_bot_said)
	main.den_director.den_woke.connect(func(_index: int, _at: Vector2, horde: int) -> void:
		_dens_woken += 1
		_note("den woke, horde %d" % horde))
	main.den_director.boss_released.connect(func(_index: int, boss: EnemyVariant, hp_scale: float) -> void:
		_den_bosses_out += 1
		_essence_dropped += boss.essence
		_note("den boss out: %d HP, %d essence" % [roundi(boss.max_hp(hp_scale)), boss.essence]))
	world.boss_ended.connect(_on_boss_ended)
	world.essence_collected.connect(func(units: int) -> void: _essence_got += units)
	waves.set_stream(true)
	bot.set_active(true)
	main.set_time(false, SPEED)

	var rock: PackedFloat32Array = PackedFloat32Array()
	var think: PackedFloat32Array = PackedFloat32Array()
	var samples: int = 0
	var plugged: int = 0
	var short: int = 0
	var short_away: int = 0
	var next_sample: float = 10.0
	var next_line: float = 60.0
	game_time = 0.0
	while game_time < RUN_MINUTES * 60.0 and run_state.core_hp > 0:
		await next_frame()
		if FrameCosts.last.get(&"bot_rock", 0) > 0:
			rock.append(FrameCosts.last[&"bot_rock"] / 1000.0)
		if FrameCosts.last.get(&"bot", 0) > 0:
			think.append(FrameCosts.last[&"bot"] / 1000.0)
		if game_time < next_sample:
			continue
		next_sample += 10.0
		var corridor: String = _corridor(bot) if cave_world else "-"
		if corridor.begins_with("open") or corridor.begins_with("PLUGGED"):
			samples += 1
			plugged += 1 if corridor.begins_with("PLUGGED") else 0
		var want: int = bot.profile.turrets_base + roundi(bot.profile.turrets_per_wave * bot.wave)
		var total: int = bot._count_turrets()
		var away: int = bot._away_turrets()
		var front: int = total - away - bot._air_turrets() - bot._diggers_home()
		if front < want:
			short += 1
			short_away += 1 if away >= want - front else 0
		if game_time >= next_line:
			next_line += 60.0
			_note("L%d core %d | front %d of %d, air %d, away %d, miners %d | rubble %d essence %d | corridor %s" % [
				bot.wave, run_state.core_hp, front, want, bot._air_turrets(), away, bot._miners().size(), rubble(),
				run_state.amount_of(ResourceCatalog.ESSENCE), corridor])
	_note("BOT RUN: %s at L%d after %.1f min, core %d, %d kills | corridor plugged %d of %d samples | front short %d samples, %d of them made up by turrets away | dens woken %d, bosses out %d, killed %d, at core %d, essence on den bosses %d, picked up (all bosses) %d" % [
		"FELL" if run_state.core_hp <= 0 else "stands", bot.wave, game_time / 60.0, run_state.core_hp, kills,
		plugged, samples, short, short_away, _dens_woken, _den_bosses_out, _den_bosses_killed,
		_den_bosses_at_core, _essence_dropped, _essence_got])
	_note("COST: bot_rock %s | bot %s" % [_spread(rock), _spread(think)])
	_note("DID: %s" % _did)
	await _end_run()


func _note(text: String) -> void:
	print("[%s %5.1f min] %s" % [_label, game_time / 60.0, text])


func _on_boss_ended(slot: int, reached_core: bool, hp_left: float) -> void:
	var boss: EnemyVariant = world.variant_in_slot(slot)
	if boss == null:
		return
	if boss.from_den:
		_den_bosses_at_core += 1 if reached_core else 0
		_den_bosses_killed += 0 if reached_core else 1
	_note("%s boss %s" % ["den" if boss.from_den else "wave",
		"reached the core with %d HP" % roundi(hp_left) if reached_core else "killed"])


# Counts what the bot does by its first two words, and logs its digging as it happens.
func _on_bot_said(line: String) -> void:
	var text: String = line.trim_prefix("Bot: ")
	var words: PackedStringArray = text.split(" ")
	var key: String = " ".join(words.slice(0, 2))
	_did[key] = _did.get(key, 0) + 1
	if text.begins_with("Marked") or text.begins_with("Gave up") or text.begins_with("Breaking"):
		_note(text)


# Whether the bot's corridor lets anything through: a walk along it over open pixels, with and
# without its buildings in the way. "uncut" while rock still closes it.
func _corridor(bot: BotPlayer) -> String:
	if bot._dig_target == Vector2.INF or not bot._is_digger(bot._digger):
		return "none"
	var dir: Vector2 = core_at.direction_to(bot._dig_target)
	var from: int = roundi(bot._hollow)
	# Up to the digger's front edge and a little on: the rock past it isn't cut yet.
	var to: int = roundi((buildings.layout.position_of(bot._digger) - core_at).dot(dir)) + 5
	if to - from < 12:
		return "none"
	if not _walkable(dir, from, to, {}):
		return "uncut"
	var bodies: Dictionary[Vector2i, bool] = {}
	var in_it: PackedStringArray = []
	var half: int = floori(BuildingLayout.BODY / 2.0)
	for slot: int in buildings.layout.slots():
		var at: Vector2 = buildings.layout.position_of(slot)
		var along: float = (at - core_at).dot(dir)
		if along < from or along > to + 3 or absf((at - core_at).dot(dir.orthogonal())) > CORRIDOR_SIDE:
			continue
		in_it.append(BuildingCatalog.NAMES[buildings.layout.kind_of(slot)])
		for y: int in range(-half, half + 1):
			for x: int in range(-half, half + 1):
				bodies[Vector2i(at.floor()) + Vector2i(x, y)] = true
	return "%s, %d px long, holds %s" % ["open" if _walkable(dir, from, to, bodies) else "PLUGGED", to - from, in_it]


# Flood fill over the open pixels of the strip from [param from] to [param to] px out.
func _walkable(dir: Vector2, from: int, to: int, bodies: Dictionary[Vector2i, bool]) -> bool:
	var side: Vector2 = dir.orthogonal()
	var queue: Array[Vector2i] = []
	var seen: Dictionary[Vector2i, bool] = {}
	for s: int in range(-CORRIDOR_SIDE, CORRIDOR_SIDE + 1):
		queue.append(Vector2i((core_at + dir * from + side * s).floor()))
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_back()
		if seen.has(cell):
			continue
		seen[cell] = true
		var offset: Vector2 = Vector2(cell) + Vector2(0.5, 0.5) - core_at
		var along: float = offset.dot(dir)
		if along < from - 2 or absf(offset.dot(side)) > CORRIDOR_SIDE or bodies.has(cell) \
				or main.masks.has(core_at + offset, WorldMasks.SOLID):
			continue
		if along >= to:
			return true
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			queue.append(cell + step)
	return false


func _spread(values: PackedFloat32Array) -> String:
	if values.is_empty():
		return "never ran"
	values.sort()
	return "%d times, median %.2f ms, p95 %.2f, max %.2f" % [values.size(), values[values.size() / 2],
		values[mini(int(values.size() * 0.95), values.size() - 1)], values[-1]]


## Why the digger stands still on the seeds where the bot never gets out: what stops its next
## step, every 20 s of the first 180 s (they stalled within the first minute until #33), and the kills
## so far: any kill means the corridor reached the enemy.
func test_why_the_digger_stops() -> void:
	for map_seed: int in [9218256, 1717]:
		_label = "digger %d" % map_seed
		arena = 0
		core_pickup = true
		await start_game(false, true, func(game: Main) -> void:
			(game.get_node("GpuWorld") as GpuWorld).terrain = CAVE_TERRAIN, -1.0, map_seed, map_seed)
		Engine.max_fps = 0
		var bot: BotPlayer = main.bot_player
		bot.status_changed.connect(_on_bot_said)
		waves.set_stream(true)
		bot.set_active(true)
		main.set_time(false, SPEED)
		game_time = 0.0
		while game_time < 180.0:
			await run_for(20.0)
			_note("%d kills | %s" % [kills, _digger_state(bot)])
		await _end_run()
	pass_test("numbers only")


## A den woken by hand once the bot has a base: does its boss get killed on the way in, how long
## does it live, and is its essence picked up?
func test_den_boss_in_a_bot_run() -> void:
	for map_seed: int in SEEDS:
		_label = "den boss %d" % map_seed
		_den_bosses_out = 0
		_den_bosses_killed = 0
		_den_bosses_at_core = 0
		_essence_got = 0
		arena = 0
		core_pickup = true
		await start_game(false, true, Callable(), -1.0, map_seed, map_seed)
		Engine.max_fps = 0
		var dens: DenDirector = main.den_director
		dens.boss_released.connect(func(index: int, boss: EnemyVariant, hp_scale: float) -> void:
			_den_bosses_out += 1
			_note("den boss out: %d HP, %d essence, %d px from the core, %d turrets, base dps %d" % [
				roundi(boss.max_hp(hp_scale)), boss.essence, roundi(dens.position_of(index).distance_to(core_at)),
				main._built_turrets(), roundi(buildings.total_dps())]))
		world.boss_ended.connect(_on_boss_ended)
		world.essence_collected.connect(func(units: int) -> void:
			_essence_got += units
			_note("essence +%d" % units))
		waves.set_stream(true)
		main.bot_player.set_active(true)
		main.set_time(false, SPEED)
		game_time = 0.0
		await run_for(480.0)
		var nearest: int = -1
		for index: int in DenDirector.MAX_DENS:
			if dens.position_of(index) != Vector2.INF and dens.is_open(index) \
					and dens.state_of(index) == DenDirector.State.ASLEEP and (nearest < 0 \
					or dens.position_of(index).distance_to(core_at) < dens.position_of(nearest).distance_to(core_at)):
				nearest = index
		if nearest >= 0:
			dens.wake(nearest)
			_note("woke den %d, horde %d" % [nearest, dens.left_in(nearest)])
			await run_until(func() -> bool: return _den_bosses_killed + _den_bosses_at_core > 0 \
				or run_state.core_hp <= 0, 720.0)
			await run_for(45.0) # Time to pick the shards up.
		_note("DEN BOSS: out %d, killed %d, at core %d, essence picked up %d, core %d, L%d" % [_den_bosses_out,
			_den_bosses_killed, _den_bosses_at_core, _essence_got, run_state.core_hp, waves.wave])
		await _end_run()
	pass_test("numbers only")


func _digger_state(bot: BotPlayer) -> String:
	if not bot._is_digger(bot._digger):
		return "no digger"
	var at: Vector2 = buildings.layout.position_of(bot._digger)
	var dir: Vector2 = core_at.direction_to(bot._dig_target)
	var along: float = (at - core_at).dot(dir)
	var to: Vector2 = (core_at + dir * minf(along + bot.dig_step, bot._dig_stop)).floor() + Vector2(0.5, 0.5)
	var ignore: Array[int] = [bot._digger]
	var rock: PackedStringArray = []
	for y: int in range(-3, 4):
		for x: int in range(-3, 4):
			if main.masks.has(to + Vector2(x, y), WorldMasks.SOLID):
				rock.append("%d,%d" % [x, y])
	# What the rock there is made of: "*" = marked for digging.
	var area: Rect2i = Rect2i(Vector2i(to.floor()) - Vector2i(3, 3), Vector2i(7, 7))
	var made_of: Dictionary[String, int] = {}
	for cell: int in world.debug_cells(area):
		var material: int = cell & 0xFF
		var key: String = "%s%d" % ["* " if cell & (1 << 24) else "", material]
		if material == PixelMaterial.STONE:
			key += " " + PixelMaterial.stone_name(PixelMaterial.hardness_of(cell))
		made_of[key] = made_of.get(key, 0) + 1
	var heights: PackedFloat32Array = world._rd.texture_get_data(world._height_tex, 0).to_float32_array()
	var own: Vector2i = Vector2i(at.floor())
	var there: Vector2i = Vector2i(to.floor())
	var rise: float = heights[(there.y * world_px + there.x) * 2] - heights[(own.y * world_px + own.x) * 2]
	rock.clear() # The counts say more than the cells.
	rock.append("%s, ground %+.1f levels" % [made_of, rise])
	return "digger %d px out, next step refused: '%s' | relay in reach %s, by a den %s | %s | %s | power %d" % [
		roundi(along), actions.refusal(to, ignore), bot._buildings.network.planned_anchor_at(to) != Network.NONE,
		bot._wakes_den(to), rock, buildings.info(bot._digger).status(),
		run_state.amount_of(ResourceCatalog.POWER)]


func _end_run() -> void:
	main.queue_free()
	main = null
	await get_tree().process_frame
	await get_tree().process_frame
	MapSetup.clear()
	Engine.time_scale = 1.0
