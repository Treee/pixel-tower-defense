extends GutTest
## The UI groundwork: preferences (display settings saved between runs) and code-made icons.

const TEST_PATH: String = "user://test_preferences.cfg"


func after_each() -> void:
	DirAccess.remove_absolute(TEST_PATH)


func test_resolutions_are_16_by_9_smallest_first() -> void:
	var previous: int = 0
	for size: Vector2i in UiPreferences.RESOLUTIONS:
		assert_gt(size.x, previous, "sorted by width")
		assert_almost_eq(size.x / float(size.y), 16.0 / 9.0, 0.01, "%s is about 16:9" % size)
		previous = size.x


func test_fit_keeps_a_size_that_fits() -> void:
	assert_eq(UiPreferences.fit(Vector2i(1600, 900), Vector2i(1920, 1040)), Vector2i(1600, 900))


func test_fit_falls_back_to_the_largest_that_fits() -> void:
	# A 1080p screen minus the taskbar can't show a 1920x1080 window.
	assert_eq(UiPreferences.fit(Vector2i(1920, 1080), Vector2i(1920, 1040)), Vector2i(1600, 900))
	assert_eq(UiPreferences.fit(Vector2i(3840, 2160), Vector2i(800, 600)), UiPreferences.RESOLUTIONS[0],
		"nothing fits: the smallest")


func test_settings_survive_a_save_and_load() -> void:
	var saved: UiPreferences = autofree(UiPreferences.new())
	saved.load_from(TEST_PATH)
	saved.window_mode = UiPreferences.WindowMode.FULLSCREEN
	saved.resolution = Vector2i(1920, 1080)
	saved.save()
	var loaded: UiPreferences = autofree(UiPreferences.new())
	loaded.load_from(TEST_PATH)
	assert_eq(loaded.window_mode, UiPreferences.WindowMode.FULLSCREEN)
	assert_eq(loaded.resolution, Vector2i(1920, 1080))


func test_the_core_color_is_kept_opaque_and_falls_back_to_cyan() -> void:
	var saved: UiPreferences = autofree(UiPreferences.new())
	saved.load_from(TEST_PATH)
	watch_signals(saved)
	saved.set_core_color(Color(1.0, 0.2, 0.4, 0.3))
	assert_signal_emitted_with_parameters(saved, "core_color_changed", [Color(1.0, 0.2, 0.4, 1.0)])
	var loaded: UiPreferences = autofree(UiPreferences.new())
	loaded.load_from(TEST_PATH)
	assert_eq(loaded.core_color, Color(1.0, 0.2, 0.4, 1.0), "saved, and never see-through")
	var file: ConfigFile = ConfigFile.new()
	file.load(TEST_PATH)
	file.set_value(UiPreferences.DISPLAY, "core_color", "red")
	file.save(TEST_PATH)
	loaded.load_from(TEST_PATH)
	assert_eq(loaded.core_color, UiPreferences.DEFAULT_CORE_COLOR, "a bad value falls back")


func test_unknown_values_fall_back_to_defaults() -> void:
	var file: ConfigFile = ConfigFile.new()
	file.set_value(UiPreferences.DISPLAY, "window_mode", 7)
	file.set_value(UiPreferences.DISPLAY, "resolution", Vector2i(1234, 567))
	file.set_value("future", "something", true)
	file.save(TEST_PATH)
	var loaded: UiPreferences = autofree(UiPreferences.new())
	loaded.load_from(TEST_PATH)
	assert_eq(loaded.window_mode, UiPreferences.WindowMode.WINDOWED)
	assert_eq(loaded.resolution, UiPreferences.DEFAULT_RESOLUTION)
	loaded.save()
	file.load(TEST_PATH)
	assert_true(file.get_value("future", "something", false), "saving keeps sections it doesn't know")


func test_building_icons_match_the_glyphs_the_gpu_draws() -> void:
	var image: Image = UiIcons.glyph_image(BuildingCatalog.GLYPHS[BuildingCatalog.GUN], BuildingCatalog.COLORS[BuildingCatalog.GUN])
	for y: int in 5:
		for x: int in 5:
			var lit: bool = BuildingCatalog.GLYPHS[BuildingCatalog.GUN] & (1 << (y * 5 + x)) != 0
			var expected: Color = BuildingCatalog.COLORS[BuildingCatalog.GUN]
			if not lit:
				expected = Color(expected * UiIcons.GLYPH_SHADE, 1.0)
			# The image stores 8 bits a channel, so compare within one step.
			var got: Color = image.get_pixel(x, y)
			assert_almost_eq(Vector4(got.r, got.g, got.b, got.a), Vector4(expected.r, expected.g, expected.b, expected.a),
				Vector4.ONE / 255.0, "pixel %d,%d" % [x, y])


func test_every_building_tool_and_resource_has_an_icon() -> void:
	assert_eq(BuildingCatalog.GLYPHS.size(), BuildingCatalog.NAMES.size(), "a glyph per building kind")
	for tool_id: int in BuildController.TOOL_ORDER:
		assert_not_null(UiIcons.tool(tool_id), "tool %d" % tool_id)
	for resource: int in ResourceCatalog.count():
		assert_ne(UiIcons.resource(resource), UiIcons.missing(), ResourceCatalog.NAMES[resource])


func test_icons_are_scaled_and_cached() -> void:
	var icon: Texture2D = UiIcons.building(BuildingCatalog.GUN, 3)
	assert_eq(icon.get_size(), Vector2(15, 15))
	assert_same(UiIcons.building(BuildingCatalog.GUN, 3), icon)


func test_unknown_content_gets_the_missing_icon() -> void:
	assert_same(UiIcons.building(99), UiIcons.missing())
	assert_same(UiIcons.resource(-1), UiIcons.missing())
	assert_same(UiIcons.tool(12345), UiIcons.missing())


func test_rows_image_reads_lit_and_shaded_pixels() -> void:
	var image: Image = UiIcons.rows_image(["#+", "."], Color.WHITE)
	assert_eq(image.get_size(), Vector2i(2, 2))
	assert_eq(image.get_pixel(0, 0), Color.WHITE)
	assert_true(image.get_pixel(1, 0).a > 0.0 and image.get_pixel(1, 0).r < 1.0, "shade")
	assert_eq(image.get_pixel(0, 1).a, 0.0, "empty")
