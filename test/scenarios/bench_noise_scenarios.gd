extends ScenarioTest
## What the `noise` step (Main._step_noise: spread, nests and dens listening) costs in a real
## game: the full surface map, stream mode, the bot building and fighting. Reports numbers.

const WARM_UP: float = 60.0
const MEASURED: float = 120.0


func test_noise_step_in_a_bot_run() -> void:
	arena = 0
	await start_game(false, true, func(game: Main) -> void: game.noise_on = true)
	waves.set_stream(true)
	main.bot_player.set_active(true)
	await run_for(WARM_UP)
	# Only the frames that stepped: the noise doesn't step every frame.
	var steps: PackedFloat32Array = PackedFloat32Array()
	var left: float = MEASURED
	while left > 0.0:
		await next_frame()
		left -= get_process_delta_time()
		var usec: int = FrameCosts.last.get(&"noise", 0)
		if usec > 0:
			steps.append(usec / 1000.0)
	assert_gt(steps.size(), 0, "the noise stepped")
	if steps.is_empty():
		return
	steps.sort()
	gut.p("noise on %d px, %d buildings, %d kills: %d steps in %.0f s, median %.2f ms, p95 %.2f, max %.2f" % [
		world_px, buildings.layout.slots().size(), kills, steps.size(), MEASURED, steps[steps.size() / 2],
		steps[mini(int(steps.size() * 0.95), steps.size() - 1)], steps[-1]])
	gut.p("state: %s" % main.debug_noise())
