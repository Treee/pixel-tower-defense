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


const RELEASE: Dictionary = {"tag_name": "v0.1.0", "assets": [
	{"name": "notes.txt", "browser_download_url": "https://x/notes.txt", "size": 5},
	{"name": "PixelTowerDefense-windows.zip", "browser_download_url": "https://x/game.zip", "size": 900},
	{"name": "PixelTowerDefense.pck", "browser_download_url": "https://x/game.pck", "size": 12,
		"digest": "sha256:AAA"},
	{"name": "PixelTowerDefense-engine.exe", "browser_download_url": "https://x/engine.exe", "size": 1234,
		"digest": "sha256:BBB"},
]}


func test_pick_asset_by_suffix_with_its_hash() -> void:
	assert_eq(UpdateVersion.pick_asset(RELEASE, UpdateVersion.PACK_SUFFIX),
		{"name": "PixelTowerDefense.pck", "url": "https://x/game.pck", "size": 12, "sha256": "aaa"})
	assert_eq(UpdateVersion.pick_asset(RELEASE, UpdateVersion.ENGINE_SUFFIX),
		{"name": "PixelTowerDefense-engine.exe", "url": "https://x/engine.exe", "size": 1234, "sha256": "bbb"})
	assert_eq(UpdateVersion.pick_asset({"assets": []}, UpdateVersion.PACK_SUFFIX), {})
	assert_eq(UpdateVersion.pick_asset({}, UpdateVersion.PACK_SUFFIX), {})


func test_pick_asset_without_digest_has_no_hash() -> void:
	var release: Dictionary = {"assets": [{"name": "a.pck", "browser_download_url": "u", "size": 1}]}
	assert_eq(str(UpdateVersion.pick_asset(release, ".pck").sha256), "")


func test_same_engine_downloads_only_the_pack() -> void:
	var pack: Dictionary = UpdateVersion.pick_asset(RELEASE, UpdateVersion.PACK_SUFFIX)
	var engine: Dictionary = UpdateVersion.pick_asset(RELEASE, UpdateVersion.ENGINE_SUFFIX)
	assert_eq(UpdateVersion.assets_to_download(pack, engine, "BBB", true), [pack])


func test_new_engine_downloads_both() -> void:
	var pack: Dictionary = UpdateVersion.pick_asset(RELEASE, UpdateVersion.PACK_SUFFIX)
	var engine: Dictionary = UpdateVersion.pick_asset(RELEASE, UpdateVersion.ENGINE_SUFFIX)
	assert_eq(UpdateVersion.assets_to_download(pack, engine, "ccc", true), [pack, engine])
	# An old build with the pck inside its exe needs the engine-only exe too.
	assert_eq(UpdateVersion.assets_to_download(pack, engine, "bbb", false), [pack, engine])
	# No hash from GitHub: can't tell, so take the engine to be safe.
	var unhashed: Dictionary = engine.duplicate()
	unhashed.sha256 = ""
	assert_eq(UpdateVersion.assets_to_download(pack, unhashed, "bbb", true), [pack, unhashed])


func test_missing_files_mean_no_update() -> void:
	var pack: Dictionary = UpdateVersion.pick_asset(RELEASE, UpdateVersion.PACK_SUFFIX)
	var engine: Dictionary = UpdateVersion.pick_asset(RELEASE, UpdateVersion.ENGINE_SUFFIX)
	assert_eq(UpdateVersion.assets_to_download({}, engine, "bbb", true), [] as Array[Dictionary])
	assert_eq(UpdateVersion.assets_to_download(pack, {}, "bbb", false), [] as Array[Dictionary])
