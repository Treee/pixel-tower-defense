# test_update_version

`test/unit/test_update_version.gd` · extends `GutTest`

UpdateVersion: build numbers, which build is newer, and picking the download from a release.

## Constants

`RELEASE: Dictionary`

## Methods

- `test_parse_plain_and_nightly() -> void`
- `test_unreadable_versions_are_dev() -> void`
- `test_newer_nightly_by_build_time() -> void`
- `test_version_numbers_beat_build_time() -> void`
- `test_dev_builds_never_update() -> void`
- `test_pick_asset_by_suffix_with_its_hash() -> void`
- `test_pick_asset_without_digest_has_no_hash() -> void`
- `test_same_engine_downloads_only_the_pack() -> void`
- `test_new_engine_downloads_both() -> void`
- `test_missing_files_mean_no_update() -> void`

## Uses

[UpdateVersion](UpdateVersion.md)
