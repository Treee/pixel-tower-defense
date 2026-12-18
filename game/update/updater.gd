class_name GameUpdater
extends Node
## Keeps a shipped build up to date from GitHub Releases (autoload `Updater`, scene updater.tscn).
##
## The game ships as an exe (the Godot engine, ~100 MB, the same from build to build) and a pck
## beside it with the same name (the game itself, a few MB). check() asks GitHub for the latest
## release; if it is newer than this build, update() downloads its pck, and its engine exe only
## when that differs from the running one (UpdateVersion.assets_to_download compares SHA-256),
## next to the running files, then swaps them: Windows won't overwrite a running exe but lets it
## be renamed, so each old file becomes "<name>.old", the download takes its name, and the game
## restarts. If a rename is refused, a hidden PowerShell helper waits for the game to close,
## moves the files in and starts it again. The next start deletes the leftovers. Player
## data lives in user:// and is never touched. Builds run from the editor never update, and
## where the folder can't be written (Program Files) or the OS isn't Windows, update() opens the
## release page instead.

enum State { IDLE, CHECKING, UP_TO_DATE, AVAILABLE, DOWNLOADING, FAILED, UNSUPPORTED }

## The state changed (the panel redraws from `state`, `latest_version` and `message`).
signal state_changed(state: State)

const API_URL: String = "https://api.github.com/repos/Treee/pixel-tower-defense/releases/latest"
const RELEASES_PAGE: String = "https://github.com/Treee/pixel-tower-defense/releases/latest"

## Check once by itself this many seconds after start (0 = only when asked).
@export var check_on_start_delay: float = 3.0

var state: State = State.IDLE
## The newest release's version (its tag without the "v"), once checked.
var latest_version: String = ""
## Why the last check or download failed, or why updating isn't possible here.
var message: String = ""

var _pack_asset: Dictionary = {}
var _engine_asset: Dictionary = {}
## The files of the update in progress: {url, size, temp, target}, downloaded in order.
var _downloads: Array[Dictionary] = []
var _next_download: int = 0
var _page_url: String = RELEASES_PAGE

@onready var _release_request: HTTPRequest = $ReleaseRequest
@onready var _download_request: HTTPRequest = $DownloadRequest


func _ready() -> void:
	_release_request.request_completed.connect(_on_release_completed)
	_download_request.request_completed.connect(_on_download_completed)
	if UpdateVersion.is_dev(current_version()):
		_set_state(State.UNSUPPORTED, "Running a development build: updates are for downloaded builds.")
		return
	_clean_leftovers.call_deferred()
	if check_on_start_delay > 0.0:
		get_tree().create_timer(check_on_start_delay, true, false, true).timeout.connect(check)


## This build's version (project setting application/config/version).
static func current_version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", ""))


## Ask GitHub for the latest release. Ends in UP_TO_DATE, AVAILABLE or FAILED.
func check() -> void:
	if state in [State.CHECKING, State.DOWNLOADING, State.UNSUPPORTED]:
		return
	_set_state(State.CHECKING)
	var err: Error = _release_request.request(API_URL, ["Accept: application/vnd.github+json"])
	if err != OK:
		_set_state(State.FAILED, "Couldn't reach GitHub (error %d)." % err)


## Download the newer build and restart into it (or open the release page where that can't work).
func update() -> void:
	if state != State.AVAILABLE:
		return
	if not _can_replace_exe():
		OS.shell_open(_page_url)
		return
	# Hashing the ~100 MB exe takes a fraction of a second, once, when the player asks.
	var exe: String = OS.get_executable_path()
	var assets: Array[Dictionary] = UpdateVersion.assets_to_download(_pack_asset, _engine_asset,
		FileAccess.get_sha256(exe), FileAccess.file_exists(_pack_path()))
	if assets.is_empty():
		_set_state(State.FAILED, "Build %s is missing a download. Get it from the release page." % latest_version)
		return
	_downloads.clear()
	for asset: Dictionary in assets:
		var target: String = _pack_path() if asset == _pack_asset else exe
		_downloads.append({"url": str(asset.url), "size": int(asset.size),
			"temp": _temp_path(target), "target": target})
	_next_download = 0
	_set_state(State.DOWNLOADING, "%d file(s), %.1f MB" % [_downloads.size(), _total_size() / 1048576.0])
	_start_next_download()


func _start_next_download() -> void:
	var file: Dictionary = _downloads[_next_download]
	_download_request.download_file = str(file.temp)
	var err: Error = _download_request.request(str(file.url))
	if err != OK:
		_set_state(State.FAILED, "Couldn't start the download (error %d)." % err)


## How much of the download has arrived, 0 to 1.
func download_progress() -> float:
	var total: int = _total_size()
	if total <= 0 or _next_download >= _downloads.size():
		return 0.0
	var done: int = _download_request.get_downloaded_bytes()
	for i: int in _next_download:
		done += int(_downloads[i].size)
	return clampf(float(done) / float(total), 0.0, 1.0)


func _total_size() -> int:
	var total: int = 0
	for file: Dictionary in _downloads:
		total += int(file.size)
	return total


## True when update() will download in-game rather than open the release page.
func can_update_in_game() -> bool:
	return _can_replace_exe()


func _on_release_completed(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS:
		_set_state(State.FAILED, "Couldn't reach GitHub (no connection?).")
		return
	if code == 404:
		_set_state(State.FAILED, "No builds published yet.")
		return
	if code != 200:
		_set_state(State.FAILED, "GitHub answered %d. Try again later." % code)
		return
	var release: Variant = JSON.parse_string(body.get_string_from_utf8())
	if release is not Dictionary:
		_set_state(State.FAILED, "GitHub's answer couldn't be read.")
		return
	var data: Dictionary = release as Dictionary
	latest_version = str(data.get("tag_name", "")).trim_prefix("v")
	_page_url = str(data.get("html_url", RELEASES_PAGE))
	_pack_asset = UpdateVersion.pick_asset(data, UpdateVersion.PACK_SUFFIX)
	_engine_asset = UpdateVersion.pick_asset(data, UpdateVersion.ENGINE_SUFFIX)
	if not UpdateVersion.is_newer(latest_version, current_version()):
		_set_state(State.UP_TO_DATE)
	elif _pack_asset.is_empty():
		_set_state(State.FAILED, "Build %s has no Windows download." % latest_version)
	else:
		_set_state(State.AVAILABLE)


func _on_download_completed(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	var file: Dictionary = _downloads[_next_download]
	var path: String = str(file.temp)
	var size: int = FileAccess.get_size(path) if FileAccess.file_exists(path) else 0
	if result != HTTPRequest.RESULT_SUCCESS or code != 200 or size <= 0 \
			or (int(file.size) > 0 and size != int(file.size)):
		for done: Dictionary in _downloads:
			DirAccess.remove_absolute(str(done.temp))
		_set_state(State.FAILED, "The download didn't finish. Try again.")
		return
	_next_download += 1
	if _next_download < _downloads.size():
		_start_next_download()
	else:
		_install()


## Swap the running files for the downloads and restart. Every file moves or none does: a
## renamed file is put back if a later one fails, and the helper takes over.
func _install() -> void:
	var moved: Array[Dictionary] = []
	for file: Dictionary in _downloads:
		var target: String = str(file.target)
		var old: String = target + ".old"
		if FileAccess.file_exists(old):
			DirAccess.remove_absolute(old)
		var had_target: bool = FileAccess.file_exists(target)
		if had_target and DirAccess.rename_absolute(target, old) != OK:
			break
		if DirAccess.rename_absolute(str(file.temp), target) != OK:
			if had_target:
				DirAccess.rename_absolute(old, target)
			break
		moved.append({"file": file, "had_target": had_target})
	if moved.size() == _downloads.size():
		var exe: String = OS.get_executable_path()
		OS.create_process(exe, OS.get_cmdline_args())
		get_tree().quit()
		return
	for i: int in range(moved.size() - 1, -1, -1): # Put the running build back.
		var target: String = str(moved[i].file.target)
		DirAccess.rename_absolute(target, str(moved[i].file.temp))
		if moved[i].had_target:
			DirAccess.rename_absolute(target + ".old", target)
	_install_with_helper()


## Fallback when Windows refuses a rename: a hidden PowerShell waits for this process to end,
## moves the downloads over the old files and starts the game.
func _install_with_helper() -> void:
	var exe: String = OS.get_executable_path()
	var command: String = "Wait-Process -Id %d -ErrorAction SilentlyContinue" % OS.get_process_id()
	for file: Dictionary in _downloads:
		command += "; Move-Item -Force -LiteralPath %s -Destination %s" % [
			_ps_quote(str(file.temp)), _ps_quote(str(file.target))]
	command += "; Start-Process -FilePath %s" % _ps_quote(exe)
	var pid: int = OS.create_process("powershell.exe",
		["-NoProfile", "-ExecutionPolicy", "Bypass", "-WindowStyle", "Hidden", "-Command", command])
	if pid <= 0:
		_set_state(State.FAILED, "Couldn't install the update. Download it from the release page.")
		return
	get_tree().quit()


## Delete what the last update left behind (the old exe; a half-finished download). The old
## process may take a moment to exit, so wait before trying.
func _clean_leftovers() -> void:
	await get_tree().create_timer(2.0, true, false, true).timeout
	var exe: String = OS.get_executable_path()
	for path: String in [exe + ".old", _pack_path() + ".old", _temp_path(exe), _temp_path(_pack_path())]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


func _can_replace_exe() -> bool:
	if OS.has_feature("editor") or OS.get_name() != "Windows":
		return false
	var probe: String = OS.get_executable_path().get_base_dir().path_join(".update_write_test")
	var file: FileAccess = FileAccess.open(probe, FileAccess.WRITE)
	if file == null:
		return false
	file.close()
	DirAccess.remove_absolute(probe)
	return true


## The game data beside the exe: Godot loads "<exe name>.pck" from the exe's folder.
func _pack_path() -> String:
	return OS.get_executable_path().get_basename() + ".pck"


## Where a file downloads before the swap ("Game.new.exe", "Game.new.pck").
func _temp_path(target: String) -> String:
	return target.get_basename() + ".new." + target.get_extension()


static func _ps_quote(path: String) -> String:
	return "'" + path.replace("'", "''") + "'"


func _set_state(new_state: State, why: String = "") -> void:
	state = new_state
	message = why
	print("Updater: %s %s %s" % [State.keys()[new_state], latest_version, why]) # For testers' logs.
	state_changed.emit(state)
