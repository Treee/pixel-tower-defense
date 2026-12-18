extends GutTest
## UpdateVersion: build numbers, which build is newer, and picking the download from a release.


func test_parse_plain_and_nightly() -> void:
	assert_eq(UpdateVersion.parse("0.1.0"), [0, 1, 0, UpdateVersion.PLAIN_RELEASE] as Array[int])
	assert_eq(UpdateVersion.parse("v0.1.2-nightly.202612170300"), [0, 1, 2, 202612170300] as Array[int])


func test_unreadable_versions_are_dev() -> void:
	assert_true(UpdateVersion.is_dev(""))
	assert_true(UpdateVersion.is_dev("0.1.0-dev"))
	assert_true(UpdateVersion.is_dev("0.1"))
	assert_true(UpdateVersion.is_dev("0.1.0-beta"))
	assert_false(UpdateVersion.is_dev("0.1.0-nightly.1"))


func test_newer_nightly_by_build_time() -> void:
	assert_true(UpdateVersion.is_newer("v0.1.0-nightly.202612180300", "0.1.0-nightly.202612170300"))
	assert_false(UpdateVersion.is_newer("v0.1.0-nightly.202612170300", "0.1.0-nightly.202612170300"))
	assert_false(UpdateVersion.is_newer("v0.1.0-nightly.202612160300", "0.1.0-nightly.202612170300"))


func test_version_numbers_beat_build_time() -> void:
	assert_true(UpdateVersion.is_newer("v0.2.0-nightly.1", "0.1.9-nightly.202612170300"))
	assert_true(UpdateVersion.is_newer("v0.1.0", "0.1.0-nightly.202612170300"))
	assert_false(UpdateVersion.is_newer("v0.1.0-nightly.202612170300", "0.1.0"))


func test_dev_builds_never_update() -> void:
	assert_false(UpdateVersion.is_newer("v0.9.0", "0.1.0-dev"))
	assert_false(UpdateVersion.is_newer("garbage", "0.1.0"))


func test_pick_asset_takes_the_windows_exe() -> void:
	var release: Dictionary = {"tag_name": "v0.1.0", "assets": [
		{"name": "notes.txt", "browser_download_url": "https://x/notes.txt", "size": 5},
		{"name": "PixelTowerDefense-windows.exe", "browser_download_url": "https://x/game.exe", "size": 1234},
	]}
	assert_eq(UpdateVersion.pick_asset(release),
		{"name": "PixelTowerDefense-windows.exe", "url": "https://x/game.exe", "size": 1234})
	assert_eq(UpdateVersion.pick_asset({"assets": []}), {})
	assert_eq(UpdateVersion.pick_asset({}), {})
