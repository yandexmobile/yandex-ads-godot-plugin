extends "ad_screen.gd"

enum State { IDLE, LOADING, READY, SHOW_PENDING, SHOWING }

var _state := State.IDLE


func _ready() -> void:
	_build_controls()
	_action.pressed.connect(_on_action)
	_refresh_controls()


func _on_action() -> void:
	if not initialized:
		return
	match _state:
		State.IDLE:
			_set_state(State.LOADING)
			var result := _load_ad()
			if result != OK:
				_log("Load rejected: " + error_string(result))
				_set_state(State.IDLE)
		State.READY:
			_show_ready_ad()


func _show_ready_ad() -> void:
	if _state != State.READY:
		return
	_set_state(State.SHOW_PENDING)
	var result := _show_ad()
	if result != OK:
		_log("Show rejected: " + error_string(result))
		_set_state(State.READY)


func _on_loaded() -> void:
	_log("Did load")
	_set_state(State.READY)


func _on_load_failed(error: YandexAdError) -> void:
	_log_error("Did fail to load", error)
	_set_state(State.IDLE)


func _on_shown() -> void:
	_log("Did show")
	_set_state(State.SHOWING)


func _on_dismissed() -> void:
	_log("Did dismiss")
	_dispose_ad()
	_set_state(State.IDLE)


func _on_show_failed(error: YandexAdError) -> void:
	_log_error("Did fail to show", error)
	if _state == State.SHOW_PENDING and error.origin == YandexAdError.Origin.PLUGIN and error.plugin_code == ERR_UNAVAILABLE:
		_set_state(State.READY)
		return
	_dispose_ad()
	_set_state(State.IDLE)


func _set_state(state: State) -> void:
	_state = state
	_refresh_controls()


func _refresh_controls() -> void:
	_action.text = "Show ad" if _state in [State.READY, State.SHOW_PENDING, State.SHOWING] else "Load ad"
	_set_action_disabled(not initialized or _state not in [State.IDLE, State.READY])


func _load_ad() -> Error:
	return ERR_UNCONFIGURED


func _show_ad() -> Error:
	return ERR_UNCONFIGURED


func _dispose_ad() -> void:
	pass
