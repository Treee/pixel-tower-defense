extends SceneTree
## Runs ProgressionSim headless with knobs from the command line, for trying presets fast:
## godot --headless --path . -s game/tools/progression_sim_cli.gd -- levels_per_ring=3 ascend_at=1e6,5e6
## Any ProgressionSettings knob (bool, int, float, list of floats). Prints the runs and the
## milestone pace. The editor runner (progression_sim_runner.gd) prints everything.

func _init() -> void:
	var knobs: ProgressionSettings = ProgressionSettings.new()
	for arg: String in OS.get_cmdline_user_args():
		var parts: PackedStringArray = arg.split("=")
		var current: Variant = knobs.get(parts[0])
		match typeof(current):
			TYPE_BOOL: knobs.set(parts[0], parts[1] == "true")
			TYPE_INT: knobs.set(parts[0], parts[1].to_int())
			TYPE_FLOAT: knobs.set(parts[0], parts[1].to_float())
			TYPE_PACKED_FLOAT64_ARRAY:
				var list: PackedFloat64Array = []
				for v: String in parts[1].split(","):
					list.append(v.to_float())
				knobs.set(parts[0], list)
			_: push_error("unknown knob " + parts[0])
	var sim: ProgressionSim = ProgressionSim.new(knobs)
	var c: ProgressionSim.Campaign = sim.play()
	var text: String = ProgressionSim.report(c)
	print(text.split("\n\nmilestone")[0])
	var line: String = "ascend at h:"
	for h: float in c.ascension_hours:
		line += " %.1f" % h
	print(line)
	# Milestone gaps per decade block
	var marks: Array[float] = [1e4, 1e5, 1e6, 1e7, 1e8, 2e8, 5e8, 1e9]
	var out: String = "reached at h:"
	for hit: ProgressionSim.MilestoneHit in c.hits:
		if hit.milestone.kills in marks:
			out += " %s=%.1f" % [ProgressionSim.short_number(hit.milestone.kills), hit.hours]
	print(out)
	var gap: float = 0.0
	var last: float = 0.0
	for hit: ProgressionSim.MilestoneHit in c.hits:
		gap = maxf(gap, hit.hours - last)
		last = hit.hours
	print("longest milestone gap %.1f h" % gap)
	quit()
