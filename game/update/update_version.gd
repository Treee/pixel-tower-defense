class_name UpdateVersion
extends RefCounted
## Build numbers and GitHub releases for the in-game updater (static, unit tested).
##
## A build's version is `application/config/version`: "0.1.0" for a plain release,
## "0.1.0-nightly.202612170300" for a nightly (the number is the build's UTC time,
## YYYYMMDDHHMM), and anything with "dev" in it (like the project's own "0.1.0-dev") for a
## build run from the editor, which never updates. A release's tag is the version with a
## leading "v".
##
## A release carries the game in three files: "<name>-windows.zip" (exe and pck together, for
## the first download), the game data alone ("*.pck", a few MB) and the Godot engine alone
## ("*-engine.exe", about 100 MB). An update always takes the pck and takes the engine only
## when it differs from the running exe (GitHub gives each file's SHA-256 as its "digest").

const PACK_SUFFIX: String = ".pck"
const ENGINE_SUFFIX: String = "-engine.exe"
## A plain release outranks every nightly with the same major.minor.patch.
const PLAIN_RELEASE: int = 1 << 62


## True for builds that can't be compared (editor runs, empty or unreadable versions).
static func is_dev(version: String) -> bool:
	return version.is_empty() or version.contains("dev") or parse(version).is_empty()


## [major, minor, patch, nightly] or [] when the text isn't a version. A leading "v" is allowed.
static func parse(version: String) -> Array[int]:
	var text: String = version.strip_edges().trim_prefix("v")
	var nightly: int = PLAIN_RELEASE
	var dash: int = text.find("-")
	if dash >= 0:
		var suffix: String = text.substr(dash + 1)
		text = text.substr(0, dash)
		if not suffix.begins_with("nightly.") or not suffix.trim_prefix("nightly.").is_valid_int():
			return []
		nightly = suffix.trim_prefix("nightly.").to_int()
	var parts: PackedStringArray = text.split(".")
	if parts.size() != 3:
		return []
	var out: Array[int] = []
	for part: String in parts:
		if not part.is_valid_int():
			return []
		out.append(part.to_int())
	out.append(nightly)
	return out


## True when `latest` is a newer build than `current`. Dev or unreadable versions never are.
static func is_newer(latest: String, current: String) -> bool:
	if is_dev(latest) or is_dev(current):
		return false
	var a: Array[int] = parse(latest)
	var b: Array[int] = parse(current)
	for i: int in a.size():
		if a[i] != b[i]:
			return a[i] > b[i]
	return false


## The release asset whose name ends in `suffix` (the API's JSON as a Dictionary), or {} if
## none. Returns {name, url, size, sha256}; sha256 is lowercase hex, "" when GitHub gave none.
static func pick_asset(release: Dictionary, suffix: String) -> Dictionary:
	var assets: Array = release.get("assets", []) as Array
	for asset: Variant in assets:
		if asset is not Dictionary:
			continue
		var entry: Dictionary = asset as Dictionary
		var asset_name: String = str(entry.get("name", ""))
		if asset_name.ends_with(suffix):
			var digest: String = str(entry.get("digest", "")).to_lower()
			return {
				"name": asset_name,
				"url": str(entry.get("browser_download_url", "")),
				"size": int(entry.get("size", 0)),
				"sha256": digest.trim_prefix("sha256:") if digest.begins_with("sha256:") else "",
			}
	return {}


## Which assets an update needs: [pack] or [pack, engine], or [] when it can't be done (no
## pack, or an engine is needed and the release has none). The engine is needed when this
## build has no pck file beside its exe (an old build with the pck embedded), when the release
## doesn't say what its engine's hash is, or when the hash differs from the running exe's.
static func assets_to_download(pack: Dictionary, engine: Dictionary, own_exe_sha256: String,
		has_pack_file: bool) -> Array[Dictionary]:
	if pack.is_empty():
		return []
	var engine_hash: String = str(engine.get("sha256", ""))
	var same_engine: bool = has_pack_file and not engine_hash.is_empty() \
			and engine_hash == own_exe_sha256.to_lower()
	if same_engine:
		return [pack]
	if engine.is_empty():
		return []
	return [pack, engine]
