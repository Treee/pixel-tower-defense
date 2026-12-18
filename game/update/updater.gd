class_name GameUpdater
extends Node
## Keeps a shipped build up to date from GitHub Releases (autoload `Updater`, scene updater.tscn).
##
## check() asks GitHub for the latest release; if it is newer than this build, update() downloads
## its exe next to the running one and swaps them: Windows won't overwrite a running exe but lets
## it be renamed, so the running exe becomes "<name>.old", the download takes its name, and the
## game restarts. If that rename is refused, a hidden PowerShell helper waits for the game to
## close, moves the file in and starts it again. The next start deletes the leftovers. Player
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

var _asset: Dictionary = {}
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
	_set_state(State.DOWNLOADING)
	_download_request.download_file = _download_path()
	var err: Error = _download_request.request(str(_asset.url))
	if err != OK:
		_set_state(State.FAILED, "Couldn't start the download (error %d)." % err)


## How much of the download has arrived, 0 to 1.
func download_progress() -> float:
	var total: int = _download_request.get_body_size()
	if total <= 0:
		total = int(_asset.get("size", 0))
	return clampf(float(_download_request.get_downloaded_bytes()) / float(total), 0.0, 1.0) if total > 0 else 0.0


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
	_asset = UpdateVersion.pick_asset(data)
	if not UpdateVersion.is_newer(latest_version, current_version()):
		_set_state(State.UP_TO_DATE)
	elif _asset.is_empty():
		_set_state(State.FAILED, "Build %s has no Windows download." % latest_version)
	else:
		_set_state(State.AVAILABLE)


func _on_download_completed(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	var path: String = _download_path()
	var size: int = FileAccess.get_size(path) if FileAccess.file_exists(path) else 0
	if result != HTTPRequest.RESULT_SUCCESS or code != 200 or size <= 0 \
			or (int(_asset.size) > 0 and size != int(_asset.size)):
		DirAccess.remove_absolute(path)
		_set_state(State.FAILED, "The download didn't finish. Try again.")
		return
	_install(path)


## Swap the running exe for the download and restart.
func _install(new_path: String) -> void:
	var exe: String = OS.get_executable_path()
	var old: String = exe + ".old"
	if FileAccess.file_exists(old):
		DirAccess.remove_absolute(old)
	if DirAccess.rename_absolute(exe, old) == OK:
		if DirAccess.rename_absolute(new_path, exe) == OK:
			OS.create_process(exe, OS.get_cmdline_args())
			get_tree().quit()
			return
		DirAccess.rename_absolute(old, exe) # Put the running build back.
	_install_with_helper(new_path, exe)


## Fallback when Windows refuses the rename: a hidden PowerShell waits for this process to end,
## moves the download over the exe and starts it.
func _install_with_helper(new_path: String, exe: String) -> void:
	var command: String = "Wait-Process -Id %d -ErrorAction SilentlyContinue; Move-Item -Force -LiteralPath %s -Destination %s; Start-Process -FilePath %s" % [
		OS.get_process_id(), _ps_quote(new_path), _ps_quote(exe), _ps_quote(exe)]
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
	for path: String in [exe + ".old", _download_path()]:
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


func _download_path() -> String:
	return OS.get_executable_path().get_basename() + ".new.exe"


static func _ps_quote(path: String) -> String:
	return "'" + path.replace("'", "''") + "'"


func _set_state(new_state: State, why: String = "") -> void:
	state = new_state
	message = why
	print("Updater: %s %s %s" % [State.keys()[new_state], latest_version, why]) # For testers' logs.
	state_changed.emit(state)
