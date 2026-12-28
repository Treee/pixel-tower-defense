# bench_bot_scenarios

`test/scenarios/bench_bot_scenarios.gd` · extends [ScenarioTest](ScenarioTest.md)

Whole bot runs in stream mode (issue #8), for what one playtest can't show: whether its digger plugs its own corridor, what den bosses bring and leave, whether prospecting starves home, and what the bot's rock search costs. One line a game minute, one "BOT RUN" line at the end; it judges nothing. Runs vary a lot, so compare several seeds: .\test\scenarios\run_scenarios.ps1 -Bench -Select bench_bot -Test cave

## Constants

- `CORRIDOR_SIDE: int = 14`: The corridor check looks this far (px) to each side of the corridor's middle line.

Also: `RUN_MINUTES: int = 25`, `SPEED: float = 3.0`, `SEEDS: Array[int] = [4242, 9218256, 1717]`

## Methods

- `test_surface_runs() -> void`
- `test_cave_prospecting() -> void`
- `test_cave_staying_home() -> void`
- `test_why_the_digger_stops() -> void`: Why the digger stands still on the seeds where the bot never gets out: what stops its next step, every 20 s of the first 180 s (they stalled within the first minute until #33), and the kills so far: any kill means the corridor reached the enemy.
- `test_den_boss_in_a_bot_run() -> void`: A den woken by hand once the bot has a base: does its boss get killed on the way in, how long does it live, and is its essence picked up?

## Private methods

`_bot_run`, `_note`, `_on_boss_ended`, `_on_bot_said`, `_corridor`, `_walkable`, `_spread`, `_digger_state`, `_end_run`

## Uses

[BotPlayer](BotPlayer.md), [BuildingCatalog](BuildingCatalog.md), [BuildingLayout](BuildingLayout.md), [DenDirector](DenDirector.md), [EnemyVariant](EnemyVariant.md), [FrameCosts](FrameCosts.md), [GpuWorld](GpuWorld.md), [Main](Main.md), [MapSetup](MapSetup.md), [Network](Network.md), [PixelMaterial](PixelMaterial.md), [ResourceCatalog](ResourceCatalog.md), [ScenarioTest](ScenarioTest.md), [WorldMasks](WorldMasks.md)
