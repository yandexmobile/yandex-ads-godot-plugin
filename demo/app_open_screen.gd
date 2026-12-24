extends "fullscreen_screen.gd"

const AndroidLifecycle = preload("android_app_open_lifecycle.gd")
const DEMO_AD_UNIT := "demo-appopenad-yandex"
const IOS_FOREGROUND_SIGNAL := &"_ios_foreground_after_background"

var _loader := YandexAppOpenAdLoader.new()
var _ad: YandexAppOpenAd
var _readiness := Label.new()
var _ios_foreground: Signal
var _android_lifecycle: AndroidLifecycle
var _android_lifecycle_available := true
var _ready_since := -1
var _android_stopped_at := -1
var _android_resumed := false
var _renderer_resumed_at := -1


func _ready() -> void:
	super()
	add_child(_readiness)
	move_child(_readiness, get_child_count() - 2)
	_readiness.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_readiness.custom_minimum_size.y = 25
	var bold := FontVariation.new()
	bold.base_font = get_theme_default_font()
	bold.variation_embolden = 0.6
	_readiness.add_theme_font_override(&"font", bold)
	_readiness.add_theme_font_size_override(&"font_size", 16)
	visibility_changed.connect(_refresh_background_eligibility)
	_loader.ad_loaded.connect(_on_ad_loaded)
	_loader.ad_failed_to_load.connect(_on_load_failed)
	if OS.get_name() == "iOS" and Engine.has_singleton(&"YandexMobileAds"):
		_observe_ios_foreground(Engine.get_singleton(&"YandexMobileAds"))
	if OS.get_name() == "Android":
		_android_lifecycle = AndroidLifecycle.new()
		_android_lifecycle.activity_stopped.connect(_on_android_stopped)
		_android_lifecycle.activity_resumed.connect(_on_android_resumed)
		_android_lifecycle_available = _android_lifecycle.start()
		if not _android_lifecycle_available:
			_log("AppOpen requires the Android host Activity lifecycle.")
			_refresh_controls()


func _load_ad() -> Error:
	return _loader.load_ad(_request(DEMO_AD_UNIT))


func _on_ad_loaded(ad: YandexAppOpenAd) -> void:
	_ad = ad
	_ad.ad_shown.connect(_on_shown)
	_ad.ad_failed_to_show.connect(_on_show_failed)
	_ad.ad_dismissed.connect(_on_dismissed)
	_ad.ad_clicked.connect(_on_clicked)
	_ad.ad_impression.connect(_on_impression)
	_on_loaded()


func _show_ad() -> Error:
	return _ad.show()


func _dispose_ad() -> void:
	if _ad != null:
		_ad.ad_shown.disconnect(_on_shown)
		_ad.ad_failed_to_show.disconnect(_on_show_failed)
		_ad.ad_dismissed.disconnect(_on_dismissed)
		_ad.ad_clicked.disconnect(_on_clicked)
		_ad.ad_impression.disconnect(_on_impression)
		_ad.dispose()
		_ad = null


func _exit_tree() -> void:
	if not _ios_foreground.is_null():
		_ios_foreground.disconnect(_on_ios_foreground_after_background)
		_ios_foreground = Signal()
	_android_stopped_at = -1
	_android_resumed = false
	_renderer_resumed_at = -1
	if _android_lifecycle != null:
		_android_lifecycle.activity_stopped.disconnect(_on_android_stopped)
		_android_lifecycle.activity_resumed.disconnect(_on_android_resumed)
		_android_lifecycle.stop()
		_android_lifecycle = null
	_loader.ad_loaded.disconnect(_on_ad_loaded)
	_loader.ad_failed_to_load.disconnect(_on_load_failed)
	_loader.dispose()
	_dispose_ad()


func _set_state(state: State) -> void:
	_ready_since = Time.get_ticks_usec() if state == State.READY and is_visible_in_tree() else -1
	super(state)


func _refresh_background_eligibility() -> void:
	# A retained screen may be underneath the internal request editor.
	_ready_since = Time.get_ticks_usec() if _state == State.READY and is_visible_in_tree() else -1
	_android_stopped_at = -1
	_android_resumed = false
	_renderer_resumed_at = -1


func _refresh_controls() -> void:
	var ready := _state == State.READY
	_action.text = "Load ad"
	_set_action_disabled(not initialized or not _android_lifecycle_available or _state != State.IDLE)
	_readiness.text = "Ad is ready to be presented" if ready else "Ad is not ready to be presented"
	_readiness.add_theme_color_override(&"font_color", Style.GREEN if ready else Color("#ff004e"))


func _notification(what: int) -> void:
	if _android_lifecycle == null:
		return
	if what == NOTIFICATION_APPLICATION_PAUSED:
		_renderer_resumed_at = -1
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		_on_android_renderer_resumed(Time.get_ticks_usec())


func _observe_ios_foreground(bridge: Object) -> void:
	if bridge == null or not bridge.has_signal(IOS_FOREGROUND_SIGNAL):
		return
	_ios_foreground = Signal(bridge, IOS_FOREGROUND_SIGNAL)
	_ios_foreground.connect(_on_ios_foreground_after_background)


func _on_ios_foreground_after_background(background_started_at_usec: int) -> void:
	if _ready_since >= 0 and _ready_since < background_started_at_usec:
		_show_ready_ad()


func _on_android_stopped(at: int) -> void:
	_android_stopped_at = at
	_android_resumed = false


func _on_android_resumed(at: int) -> void:
	if _android_stopped_at < 0 or at < _android_stopped_at:
		return
	_android_resumed = true
	_show_after_android_resume()


func _on_android_renderer_resumed(at: int) -> void:
	_renderer_resumed_at = at
	_show_after_android_resume()


func _show_after_android_resume() -> void:
	if not _android_resumed or _renderer_resumed_at < _android_stopped_at:
		return
	# Deferred delivery can occur after a different ad became ready.
	var ready_before_stop := _ready_since >= 0 and _ready_since < _android_stopped_at
	_android_stopped_at = -1
	_android_resumed = false
	if ready_before_stop:
		_show_ready_ad()
