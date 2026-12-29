# progression_sim_runner

`game/tools/progression_sim_runner.gd` · extends `EditorScript` · `@tool`

Runs ProgressionSim on a ProgressionSettings preset and prints the road to a billion: one line per run, one per milestone. Open this script in the script editor and use File > Run (Ctrl+Shift+X). Also writes user://progression_sim.csv (one row per milestone) for a spreadsheet. Change PRESET, or edit the preset's knobs in the Inspector, and run again.

## Constants

`PRESET: String = "res://game/data/progression_default.tres"`

## Private methods

`_run`

## Uses

[MilestoneCatalog](MilestoneCatalog.md), [ProgressionSettings](ProgressionSettings.md), [ProgressionSim](ProgressionSim.md)
