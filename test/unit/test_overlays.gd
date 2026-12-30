extends GutTest
## Map overlays (DESIGN.md "Overlays"): the firepower field, which layer shows (chosen by hand
## or brought by a tool), and the choice kept in the preferences.

const MAP_OVERLAYS: PackedScene = preload("res://game/overlays/map_overlays.tscn")
const TEST_PATH: String = "user://test_overlay_preferences.cfg"


func after_each() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))


func _overlays() -> MapOverlays:
	var overlays: MapOverlays = add_child_autofree(MAP_OVERLAYS.instantiate())
	overlays.add_layer(FirepowerLayer.new())
	overlays.add_layer(NoiseLayer.new())
	return overlays


func test_firepower_adds_dps_where_ranges_overlap() -> void:
	# Two guns 8 px apart, 10 px range, on a 4 px grid of 10×10 cells.
	var turrets: Array[Vector4] = [Vector4(16, 16, 10, 5), Vector4(24, 16, 10, 3)]
	var grid: PackedFloat32Array = FirepowerLayer.firepower_grid(turrets, 10, 4.0)
	assert_eq(grid[4 * 10 + 5], 8.0, "between the guns both reach")
	assert_eq(grid[4 * 10 + 2], 5.0, "left of the first only it reaches")
	assert_eq(grid[4 * 10 + 7], 3.0, "right of the second only it reaches")
	assert_eq(grid[9 * 10 + 9], 0.0, "far corner out of range")


func test_firepower_stays_inside_the_grid() -> void:
	var turrets: Array[Vector4] = [Vector4(0, 0, 12, 2)]
	var grid: PackedFloat32Array = FirepowerLayer.firepower_grid(turrets, 4, 4.0)
	assert_eq(grid.size(), 16)
	assert_eq(grid[0], 2.0, "a gun on the edge still covers the cells it reaches")


func test_firepower_picture_is_clear_where_nothing_reaches() -> void:
	var values: PackedFloat32Array = PackedFloat32Array([0.0, 4.0, 1.0, 0.0])
	var ramp: Gradient = FirepowerLayer.new().ramp
	var image: Image = FirepowerLayer.to_image(values, 2, 4.0, ramp)
	assert_eq(image.get_pixel(0, 0).a, 0.0)
	assert_gt(image.get_pixel(1, 0).a, image.get_pixel(0, 1).a, "the strongest cell is the most opaque")


func test_one_layer_shows_at_a_time() -> void:
	var overlays: MapOverlays = _overlays()
	assert_null(overlays.active_layer(), "none at the start")
	overlays.set_chosen(&"noise")
	assert_eq(overlays.active_layer().id, &"noise")
	overlays.set_chosen(&"firepower")
	assert_eq(overlays.active_layer().id, &"firepower")
	overlays.set_chosen(&"")
	assert_null(overlays.active_layer())


func test_a_tool_layer_covers_the_chosen_one_until_put_down() -> void:
	var overlays: MapOverlays = _overlays()
	overlays.set_chosen(&"noise")
	overlays.set_tool_layer(&"firepower")
	assert_eq(overlays.active_layer().id, &"firepower")
	assert_eq(overlays.chosen(), &"noise", "the hand choice is kept")
	overlays.set_tool_layer(&"")
	assert_eq(overlays.active_layer().id, &"noise", "putting the tool down restores it")


func test_unknown_layer_counts_as_none() -> void:
	var overlays: MapOverlays = _overlays()
	overlays.set_chosen(&"no_such_layer")
	assert_null(overlays.active_layer())


func test_active_changed_reports_shown_and_chosen() -> void:
	var overlays: MapOverlays = _overlays()
	watch_signals(overlays)
	overlays.set_chosen(&"noise")
	assert_signal_emitted_with_parameters(overlays, "active_changed", [&"noise", &"noise"])
	overlays.set_tool_layer(&"firepower")
	assert_signal_emitted_with_parameters(overlays, "active_changed", [&"firepower", &"noise"])


## A layer whose field is always a fresh 4×4 picture.
class StubField:
	extends OverlayLayer
	func _init() -> void:
		id = &"stub"
		cell = 8.0
		tint = Color(1, 1, 1, 0.5)
	func field() -> Image:
		return Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)


func test_field_changed_hands_the_picture_on_and_clears_it() -> void:
	var overlays: MapOverlays = _overlays()
	overlays.add_layer(StubField.new())
	watch_signals(overlays)
	overlays.set_chosen(&"stub")
	overlays.refresh()
	var shown: Array = get_signal_parameters(overlays, "field_changed")
	assert_not_null(shown[0], "the field goes out once it is read")
	assert_eq(shown[1], 8.0)
	assert_eq(shown[2], Color(1, 1, 1, 0.5))
	overlays.refresh()
	assert_signal_emit_count(overlays, "field_changed", 2, "updated in place: no new texture")
	overlays.set_chosen(&"")
	assert_null(get_signal_parameters(overlays, "field_changed")[0], "hidden: none")


## A layer whose field is a picture of the given size built on a worker thread.
class StubBuilt:
	extends OverlayLayer
	var size: int = 4
	func _init() -> void:
		id = &"built"
		cell = 8.0
	func field() -> Image:
		start_build(StubBuilt.build.bind(size))
		return null
	static func build(side: int) -> Image:
		return Image.create_empty(side, side, false, Image.FORMAT_RGBA8)
	func _take_build(built: Variant) -> Image:
		return built


func test_a_field_built_on_a_worker_shows_once_it_is_done() -> void:
	var overlays: MapOverlays = _overlays()
	overlays.add_layer(StubBuilt.new())
	overlays.set_chosen(&"built")
	overlays.refresh()
	assert_null(overlays.field_sprite.texture, "the refresh doesn't wait for it")
	await wait_until(func() -> bool: return overlays.field_sprite.texture != null, 2.0)
	assert_not_null(overlays.field_sprite.texture, "it shows in a later frame")


func test_a_built_field_is_taken_once_and_dropped_when_out_of_date() -> void:
	var overlay: StubBuilt = StubBuilt.new()
	assert_null(overlay.built_field(true), "nothing started")
	overlay.field()
	assert_eq(overlay.built_field(true).get_width(), 4)
	assert_null(overlay.built_field(true), "taken already")
	overlay.field()
	overlay.drop_build()
	assert_null(overlay.built_field(true), "dropped")
	overlay.size = 6
	overlay.field()
	assert_eq(overlay.built_field(true).get_width(), 6, "the next build counts again")


func test_chevrons_point_along_the_route() -> void:
	var path: PackedInt32Array = PackedInt32Array(range(10)) # Left to right along the top row.
	var lines: PackedVector2Array = RoutesLayer.chevron_lines([path] as Array[PackedInt32Array], 10, 2.0)
	assert_eq(lines.size(), 4, "one chevron: two segments")
	assert_eq(lines[1], lines[2], "they meet at the tip")
	assert_gt(lines[1].x, lines[0].x, "the tip points to the core")


func test_developer_layers_only_with_dev_tools() -> void:
	var overlays: MapOverlays = _overlays()
	assert_eq(overlays.layers(false).size(), 1, "noise is a developer layer")
	assert_eq(overlays.layers(true).size(), 2)


func test_tools_bring_their_overlay() -> void:
	assert_eq(Main.tool_overlay(BuildingCatalog.GUN), &"firepower")
	assert_eq(Main.tool_overlay(BuildingCatalog.TRANSMITTER), &"power")
	assert_eq(Main.tool_overlay(BuildingCatalog.GENERATOR), &"power")
	assert_eq(Main.tool_overlay(BuildController.TOOL_WALL), &"routes")
	assert_eq(Main.tool_overlay(BuildController.TOOL_NONE), &"")


func test_power_coverage_marks_what_relays_reach() -> void:
	# A working relay at (8, 8), a blueprint at (32, 8), 8 px reach, 4 px cells, 10x10 grid.
	var relays: Array[Vector3] = [
		Vector3(8, 8, PowerLayer.Cover.POWERED), Vector3(32, 8, PowerLayer.Cover.PLANNED)]
	var grid: PackedByteArray = PowerLayer.coverage_grid(relays, 8.0, 10, 4.0)
	assert_eq(grid[1 * 10 + 1], PowerLayer.Cover.POWERED, "next to the relay")
	assert_eq(grid[1 * 10 + 8], PowerLayer.Cover.PLANNED, "next to the blueprint")
	assert_eq(grid[9 * 10 + 9], PowerLayer.Cover.NONE, "far corner out of reach")


func test_build_speed_adds_up_where_transmitters_overlap() -> void:
	var relays: Array[Vector3] = [Vector3(8, 8, 10.0), Vector3(16, 8, 10.0)]
	var rates: PackedFloat32Array = PowerLayer.rate_grid(relays, 8.0, 10, 4.0)
	assert_eq(rates[1 * 10 + 0], 10.0, "one reaches it")
	assert_eq(rates[1 * 10 + 2], 20.0, "both reach it")
	assert_eq(rates[9 * 10 + 9], 0.0)
	assert_eq(PowerLayer.cover_text(PowerLayer.Cover.POWERED, 25.0), "Build speed: 25/s")


func test_power_coverage_powered_wins_over_dark_and_planned() -> void:
	var relays: Array[Vector3] = [
		Vector3(8, 8, PowerLayer.Cover.PLANNED), Vector3(8, 8, PowerLayer.Cover.POWERED),
		Vector3(8, 8, PowerLayer.Cover.DARK)]
	var grid: PackedByteArray = PowerLayer.coverage_grid(relays, 8.0, 4, 4.0)
	assert_eq(grid[1 * 4 + 1], PowerLayer.Cover.POWERED)
	var image: Image = PowerLayer.to_image(grid, 4, OverlayPalette.preset().amount)
	assert_eq(image.get_pixel(3, 3).a, 0.0, "no cover is clear")


func test_overlay_choice_is_kept_between_runs() -> void:
	var saved: UiPreferences = autofree(UiPreferences.new())
	saved.load_from(TEST_PATH)
	saved.set_overlay("firepower")
	saved.set_overlay_follows_tool(false)
	saved.set_overlay_palette(OverlayPalette.Preset.COLORBLIND)
	var loaded: UiPreferences = autofree(UiPreferences.new())
	loaded.load_from(TEST_PATH)
	assert_eq(loaded.overlay, "firepower")
	assert_false(loaded.overlay_follows_tool)
	assert_eq(loaded.overlay_palette, OverlayPalette.Preset.COLORBLIND)
	var file: ConfigFile = ConfigFile.new()
	file.set_value(UiPreferences.HUD, "overlay_palette", 99)
	file.save(TEST_PATH)
	loaded.load_from(TEST_PATH)
	assert_eq(loaded.overlay_palette, OverlayPalette.Preset.STANDARD, "an unknown preset falls back")


func test_every_preset_follows_the_strength_scheme() -> void:
	for which: int in OverlayPalette.PRESET_NAMES.size():
		var palette: OverlayPalette = OverlayPalette.preset(which)
		for ramp: Gradient in [palette.good_to_bad, palette.amount] as Array[Gradient]:
			assert_almost_eq(ramp.sample(0.0).a, OverlayPalette.FAINT_ALPHA, 0.001)
			assert_almost_eq(ramp.sample(1.0).a, OverlayPalette.STRONG_ALPHA, 0.001)
			assert_almost_eq(OverlayPalette.for_lines(ramp).sample(1.0).a, OverlayPalette.LINE_STRONG_ALPHA, 0.001)
			assert_eq(OverlayPalette.fading_in(ramp, 0.2).sample(0.0).a, 0.0)


func test_layers_of_one_meaning_share_their_colors() -> void:
	var palette: OverlayPalette = OverlayPalette.preset()
	assert_eq(FirepowerLayer.new().ramp.colors, palette.amount.colors)
	assert_eq(PowerLayer.new().ramp.colors, palette.amount.colors)
	assert_eq(FightingLayer.new().ramp.colors, palette.good_to_bad.colors)


func test_another_palette_recolors_every_layer_and_the_legend() -> void:
	var overlays: MapOverlays = _overlays()
	overlays.set_chosen(&"firepower")
	watch_signals(overlays)
	var palette: OverlayPalette = OverlayPalette.preset(OverlayPalette.Preset.COLORBLIND)
	overlays.set_palette(palette)
	assert_eq(overlays.layer(&"firepower").ramp.colors, palette.amount.colors)
	assert_eq(overlays.layer(&"noise").ramp.sample(1.0), palette.good_to_bad.sample(1.0), "hidden ones too")
	assert_signal_emitted_with_parameters(overlays, "active_changed", [&"firepower", &"firepower"])


func test_planned_and_dark_cover_are_patterns() -> void:
	var colors: Gradient = OverlayPalette.preset().amount
	var grid: PackedByteArray = PackedByteArray()
	grid.resize(64)
	grid.fill(PowerLayer.Cover.PLANNED)
	var planned: Image = PowerLayer.to_image(grid, 8, colors)
	assert_gt(planned.get_pixel(0, 3).a, 0.0, "an outline")
	assert_gt(planned.get_pixel(2, 2).a, 0.0, "a stripe")
	assert_eq(planned.get_pixel(2, 3).a, 0.0, "the ground shows between stripes")
	grid.fill(PowerLayer.Cover.DARK)
	var dark: Image = PowerLayer.to_image(grid, 8, colors)
	assert_gt(dark.get_pixel(3, 3).v, 0.5, "a pale stripe")
	assert_lt(dark.get_pixel(3, 4).v, 0.1, "on near black")
	assert_gt(dark.get_pixel(3, 4).a, 0.0)


func test_cell_index_finds_the_cell_under_a_world_spot() -> void:
	assert_eq(OverlayLayer.cell_index(Vector2(9, 5), 4.0, 10), 1 * 10 + 2)
	assert_eq(OverlayLayer.cell_index(Vector2(-1, 5), 4.0, 10), -1, "left of the map")
	assert_eq(OverlayLayer.cell_index(Vector2(5, 40), 4.0, 10), -1, "below the map")


func test_firepower_tooltip_reads_the_cell_under_the_cursor() -> void:
	var firepower: FirepowerLayer = FirepowerLayer.new(null, 16)
	assert_eq(firepower.value_at(Vector2(2, 2)), "", "nothing before the first read")
	firepower.grid = PackedFloat32Array([12.4, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
	assert_eq(firepower.value_at(Vector2(2, 2)), "Firepower: 12 DPS")
	assert_eq(firepower.value_at(Vector2(6, 2)), "Firepower: no turret reaches")
	assert_eq(firepower.value_at(Vector2(30, 2)), "", "off the map")


func test_power_tooltip_names_each_cover() -> void:
	var power: PowerLayer = PowerLayer.new(null, 8)
	power.grid = PackedByteArray([PowerLayer.Cover.POWERED, PowerLayer.Cover.DARK,
		PowerLayer.Cover.PLANNED, PowerLayer.Cover.NONE])
	power.rates = PackedFloat32Array([10.0, 0.0, 0.0, 0.0])
	assert_eq(power.value_at(Vector2(1, 1)), "Build speed: 10/s")
	assert_eq(power.value_at(Vector2(5, 1)), "Build speed: 0/s (transmitter dark)")
	assert_eq(power.value_at(Vector2(1, 5)), "Build speed: 0/s (faster once blueprints are built)")
	assert_eq(power.value_at(Vector2(5, 5)), "Build speed: 0/s")


func test_noise_tooltip_reads_the_noise_map() -> void:
	var noise: NoiseMap = NoiseMap.new(64, 16.0)
	noise.add(Vector2(20, 20), 7.0)
	var layer: NoiseLayer = NoiseLayer.new(noise, 40.0)
	assert_eq(layer.value_at(Vector2(30, 30)), "Noise: 7.0 (full at 40)")
	assert_eq(layer.value_at(Vector2(2, 2)), "Noise: 0.0 (full at 40)")


# A 5×5 distance field to a core in the middle-right (4, 2), with a wall at x = 2 except the top row.
func _routes_field() -> PackedFloat32Array:
	var inf: float = GpuWorld.INF_DIST
	var dist: PackedFloat32Array = PackedFloat32Array()
	dist.resize(25)
	for y: int in 5:
		for x: int in 5:
			dist[y * 5 + x] = absf(4 - x) + absf(2 - y) + (0.0 if x > 2 else 2.0 * y)
	for y: int in range(1, 5):
		dist[y * 5 + 2] = inf
	return dist


func test_route_walks_down_the_field_to_the_core() -> void:
	var path: PackedInt32Array = RoutesLayer.trace_route(_routes_field(), 5, Vector2i(0, 4))
	assert_eq(path[0], 4 * 5 + 0, "starts at the burrow")
	assert_eq(path[path.size() - 1], 2 * 5 + 4, "ends at the core")
	for index: int in path:
		assert_false(index % 5 == 2 and index >= 5, "never steps into the wall")


func test_route_does_not_cut_a_corner_past_a_wall() -> void:
	var path: PackedInt32Array = RoutesLayer.trace_route(_routes_field(), 5, Vector2i(1, 1))
	assert_eq(path[1], 0 * 5 + 1, "goes up round the wall's end first")


func test_route_from_a_burrow_in_rock_starts_next_to_it() -> void:
	var path: PackedInt32Array = RoutesLayer.trace_route(_routes_field(), 5, Vector2i(2, 3))
	assert_gt(path.size(), 1)
	assert_ne(path[0], 3 * 5 + 2, "the blocked cell itself is not on the route")


func test_route_off_the_grid_is_empty() -> void:
	assert_eq(RoutesLayer.trace_route(_routes_field(), 5, Vector2i(-1, 0)).size(), 0)


func test_route_picture_is_brighter_where_routes_meet() -> void:
	var counts: PackedByteArray = PackedByteArray([1, 0, 0, 0, 0, 0, 0, 0, 4])
	var colors: Gradient = RoutesLayer.new().ramp
	var image: Image = RoutesLayer.to_image(counts, 3, colors)
	assert_eq(image.get_pixel(0, 0).to_rgba32(), colors.sample(0.0).to_rgba32(), "one route: the low color")
	assert_eq(image.get_pixel(2, 2).to_rgba32(), colors.sample(1.0).to_rgba32(), "four routes: the high color")
	assert_gt(image.get_pixel(1, 1).a, 0.0, "a soft edge round the routes")
	assert_lt(image.get_pixel(1, 1).a, colors.sample(0.0).a)


func test_routes_tooltip_names_nests_and_dens() -> void:
	assert_eq(RoutesLayer.route_text(Vector2i(1, 0)), "Enemy route from 1 nest")
	assert_eq(RoutesLayer.route_text(Vector2i(2, 1)), "Enemy route from 2 nests and 1 den")
	assert_eq(RoutesLayer.route_text(Vector2i(1, 1), true), "Enemy route from 1 front and 1 den")


func test_fighting_heat_shows_cool_to_hot_and_hides_the_faintest() -> void:
	var heat: PackedFloat32Array = PackedFloat32Array([100.0, 25.0, 0.5, 0.0])
	var colors: Gradient = FightingLayer.new().ramp
	var image: Image = FightingLayer.to_image(heat, 2, 100.0, colors)
	assert_eq(image.get_pixel(0, 0).to_rgba32(), colors.sample(1.0).to_rgba32(), "the hottest cell")
	assert_gt(image.get_pixel(1, 0).a, colors.sample(0.0).a, "a quarter of the hottest is well on the way")
	assert_lt(image.get_pixel(1, 0).a, colors.sample(1.0).a)
	assert_eq(image.get_pixel(0, 1).a, 0.0, "under 1% of the hottest stays clear")
	assert_eq(image.get_pixel(1, 1).a, 0.0)


func test_fighting_heat_reads_the_activity_map() -> void:
	var activity: ActivityMap = ActivityMap.new(64, 16.0)
	activity.add(Vector2(40, 8), 50.0)
	activity.add(Vector2(8, 8), 5.0)
	var layer: FightingLayer = FightingLayer.new(activity)
	assert_not_null(layer.field())
	assert_eq(layer.value_at(Vector2(40, 8)), "Fighting heat: 50 (100% of the hottest)")
	assert_eq(layer.value_at(Vector2(8, 8)), "Fighting heat: 5.0 (10% of the hottest)")
	assert_eq(layer.value_at(Vector2(60, 60)), "Fighting: quiet")
