# progression_sim_cli

`game/tools/progression_sim_cli.gd` · extends `SceneTree`

Runs ProgressionSim headless with knobs from the command line, for trying presets fast: godot --headless --path . -s game/tools/progression_sim_cli.gd -- levels_per_ring=3 ascend_at=1e6,5e6 Any ProgressionSettings knob (bool, int, float, list of floats). Prints the runs and the milestone pace. The editor runner (progression_sim_runner.gd) prints everything.

## Methods

- `_init() -> void`

## Uses

[ProgressionSettings](ProgressionSettings.md), [ProgressionSim](ProgressionSim.md)
