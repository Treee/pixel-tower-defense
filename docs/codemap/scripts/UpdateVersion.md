# UpdateVersion

`game/update/update_version.gd` · extends `RefCounted`

Build numbers and GitHub releases for the in-game updater (static, unit tested).

A build's version is `application/config/version`: "0.1.0" for a plain release, "0.1.0-nightly.202612170300" for a nightly (the number is the build's UTC time, YYYYMMDDHHMM), and anything with "dev" in it (like the project's own "0.1.0-dev") for a build run from the editor, which never updates. A release's tag is the version with a leading "v".

A release carries the game in three files: "<name>-windows.zip" (exe and pck together, for the first download), the game data alone ("*.pck", a few MB) and the Godot engine alone ("*-engine.exe", about 100 MB). An update always takes the pck and takes the engine only when it differs from the running exe (GitHub gives each file's SHA-256 as its "digest").

## Constants

- `PLAIN_RELEASE: int = 1 << 62`: A plain release outranks every nightly with the same major.minor.patch.

Also: `PACK_SUFFIX: String = ".pck"`, `ENGINE_SUFFIX: String = "-engine.exe"`

## Methods

- `static is_dev(version: String) -> bool`: True for builds that can't be compared (editor runs, empty or unreadable versions).
- `static parse(version: String) -> Array[int]`: [major, minor, patch, nightly] or [] when the text isn't a version. A leading "v" is allowed.
- `static is_newer(latest: String, current: String) -> bool`: True when `latest` is a newer build than `current`. Dev or unreadable versions never are.
- `static pick_asset(release: Dictionary, suffix: String) -> Dictionary`: The release asset whose name ends in `suffix` (the API's JSON as a Dictionary), or {} if none. Returns {name, url, size, sha256}; sha256 is lowercase hex, "" when GitHub gave none.
- `static assets_to_download(pack: Dictionary, engine: Dictionary, own_exe_sha256: String, has_pack_file: bool) -> Array[Dictionary]`: Which assets an update needs: [pack] or [pack, engine], or [] when it can't be done (no pack, or an engine is needed and the release has none). The engine is needed when this build has no pck file beside its exe (an old build with the pck embedded), when the release doesn't say what its engine's hash is, or when the hash differs from the running exe's.

## Used by

[GameUpdater](GameUpdater.md)

## Tested by

[test_update_version](test_update_version.md)
