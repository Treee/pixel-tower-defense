@tool
extends EditorScript
## Runs ProgressionSim on a ProgressionSettings preset and prints the road to a billion:
## one line per run, one per milestone. Open this script in the script editor and use
## File > Run (Ctrl+Shift+X). Also writes user://progression_sim.csv (one row per milestone)
## for a spreadsheet. Change PRESET, or edit the preset's knobs in the Inspector, and run again.

const PRESET: String = "res://game/data/progression_default.tres"


func _run() -> void:
	var knobs: ProgressionSettings = load(PRESET) as ProgressionSettings
	var sim: ProgressionSim = ProgressionSim.new(knobs.duplicate() as ProgressionSettings)
	print("Progression sim: %s (base dps %.4f, empty tree walls at W%d)" % [PRESET, sim.settings.base_dps, sim.wall(ProgressionSim.TechTree.new())])
	var campaign: ProgressionSim.Campaign = sim.play()
	print(ProgressionSim.report(campaign))
	var file: FileAccess = FileAccess.open("user://progression_sim.csv", FileAccess.WRITE)
	if file == null:
		push_error("Can't write user://progression_sim.csv: %s" % error_string(FileAccess.get_open_error()))
		return
	file.store_csv_line(PackedStringArray(["kills", "rarity", "hours", "run"]))
	for hit: ProgressionSim.MilestoneHit in campaign.hits:
		file.store_csv_line(PackedStringArray([str(hit.milestone.worth), MilestoneCatalog.RARITY_NAMES[hit.milestone.rarity], "%.2f" % hit.hours, str(hit.run)]))
	print("Wrote %s" % ProjectSettings.globalize_path("user://progression_sim.csv"))
