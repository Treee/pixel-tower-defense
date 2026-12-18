class_name UpdatePanel
extends VBoxContainer
## The settings window's update row: this build's version, what the Updater found, and one
## button that checks, updates or retries. It only reads the Updater autoload and redraws on its
## state_changed signal (plus the progress bar while downloading).

@onready var version_label: Label = %VersionLabel
@onready var status_label: Label = %StatusLabel
@onready var action_button: Button = %ActionButton
@onready var progress_bar: ProgressBar = %ProgressBar


func _ready() -> void:
	action_button.pressed.connect(_on_action)
	Updater.state_changed.connect(func(_state: GameUpdater.State) -> void: _refresh())
	_refresh()


func _process(_delta: float) -> void:
	if Updater.state == GameUpdater.State.DOWNLOADING:
		progress_bar.value = Updater.download_progress() * 100.0


func _on_action() -> void:
	if Updater.state == GameUpdater.State.AVAILABLE:
		Updater.update()
	else:
		Updater.check()


func _refresh() -> void:
	version_label.text = "Version %s" % GameUpdater.current_version()
	var state: GameUpdater.State = Updater.state
	progress_bar.visible = state == GameUpdater.State.DOWNLOADING
	action_button.visible = state != GameUpdater.State.UNSUPPORTED
	action_button.disabled = state in [GameUpdater.State.CHECKING, GameUpdater.State.DOWNLOADING]
	match state:
		GameUpdater.State.IDLE:
			status_label.text = ""
			action_button.text = "Check for updates"
		GameUpdater.State.CHECKING:
			status_label.text = "Checking…"
			action_button.text = "Check for updates"
		GameUpdater.State.UP_TO_DATE:
			status_label.text = "You have the newest build."
			action_button.text = "Check again"
		GameUpdater.State.AVAILABLE:
			status_label.text = "Build %s is out." % Updater.latest_version
			action_button.text = "Update and restart" if Updater.can_update_in_game() else "Open download page"
		GameUpdater.State.DOWNLOADING:
			status_label.text = "Downloading %s… the game restarts when it's done." % Updater.latest_version
			action_button.text = "Updating…"
		GameUpdater.State.FAILED:
			status_label.text = Updater.message
			action_button.text = "Try again"
		GameUpdater.State.UNSUPPORTED:
			status_label.text = Updater.message
