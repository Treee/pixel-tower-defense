# GameUpdater

`game/update/updater.gd` · extends `Node` · autoload `Updater`

Keeps a shipped build up to date from GitHub Releases (autoload `Updater`, scene updater.tscn).

The game ships as an exe (the Godot engine, ~100 MB, the same from build to build) and a pck beside it with the same name (the game itself, a few MB). check() asks GitHub for the latest release; if it is newer than this build, update() downloads its pck, and its engine exe only when that differs from the running one (UpdateVersion.assets_to_download compares SHA-256), next to the running files, then swaps them: Windows won't overwrite a running exe but lets it be renamed, so each old file becomes "<name>.old", the download takes its name, and the game restarts. If a rename is refused, a hidden PowerShell helper waits for the game to close, moves the files in and starts it again. The next start deletes the leftovers. Player data lives in user:// and is never touched. Builds run from the editor never update, and where the folder can't be written (Program Files) or the OS isn't Windows, update() opens the release page instead.

## Signals

- `state_changed(state: State)`: The state changed (the panel redraws from `state`, `latest_version` and `message`).

## Properties

- `@export check_on_start_delay: float = 3.0`: Check once by itself this many seconds after start (0 = only when asked).
- `state: State = State.IDLE`
- `latest_version: String = ""`: The newest release's version (its tag without the "v"), once checked.
- `message: String = ""`: Why the last check or download failed, or why updating isn't possible here.

## Constants

`API_URL: String`, `RELEASES_PAGE: String`

## Enums

- `State { IDLE, CHECKING, UP_TO_DATE, AVAILABLE, DOWNLOADING, FAILED, UNSUPPORTED }`

## Methods

- `static current_version() -> String`: This build's version (project setting application/config/version).
- `check() -> void`: Ask GitHub for the latest release. Ends in UP_TO_DATE, AVAILABLE or FAILED.
- `update() -> void`: Download the newer build and restart into it (or open the release page where that can't work).
- `download_progress() -> float`: How much of the download has arrived, 0 to 1.
- `can_update_in_game() -> bool`: True when update() will download in-game rather than open the release page.

## Private methods

`_ready`, `_start_next_download`, `_total_size`, `_on_release_completed`, `_on_download_completed`, `_install`, `_install_with_helper`, `_clean_leftovers`, `_can_replace_exe`, `_pack_path`, `_temp_path`, `_ps_quote`, `_set_state`

## In scenes and resources

- `game/update/updater.tscn` node `.` (Node)

## Uses

[UpdateVersion](UpdateVersion.md)

## Used by

[UpdatePanel](UpdatePanel.md)
