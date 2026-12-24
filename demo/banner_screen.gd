extends "ad_screen.gd"

const DEMO_AD_UNIT := "demo-banner-yandex"

var inline := false
var _width := LineEdit.new()
var _height := LineEdit.new()
var _banner: YandexBanner
var _pending := false
var _native_height := 0.0
var _reserve := Control.new()


func _ready() -> void:
	_width.text = "320"
	_width.placeholder_text = "Width"
	_width.tooltip_text = "Width"
	_width.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	_height.text = "50"
	_height.placeholder_text = "Max height"
	_height.tooltip_text = "Max height"
	_height.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	if not inline:
		_height.free()
	_build_controls(_width, _height if inline else null)
	add_child(_reserve)
	_action.pressed.connect(_load_banner)
	visibility_changed.connect(_apply_banner_visibility)
	get_viewport().size_changed.connect(_update_reserve)


func _load_banner() -> void:
	if _pending or not initialized:
		return
	var width := _positive_size(_width.text)
	var height := _positive_size(_height.text) if inline else 0
	if width == 0 or (inline and height == 0):
		_log("Enter a positive whole number for each banner dimension.")
		return

	_dispose_banner()
	_banner = YandexBanner.new()
	_banner.position = YandexBanner.Position.BOTTOM_CENTER
	_banner.ad_size = YandexBannerAdSize.inline(width, height) if inline else YandexBannerAdSize.sticky(width)
	_banner.ad_loaded.connect(_on_loaded)
	_banner.ad_failed_to_load.connect(_on_failed)
	_banner.ad_clicked.connect(_on_clicked)
	_banner.ad_impression.connect(_on_impression)
	_banner.ad_size_changed.connect(_on_size_changed)
	add_child(_banner)
	_pending = true
	_set_action_disabled(true)
	var result := _banner.load_ad(_request(DEMO_AD_UNIT))
	if result != OK:
		_log("Load rejected: " + error_string(result))
		_dispose_banner()
		_enable_load()


func _positive_size(text: String) -> int:
	var value := text.strip_edges()
	if not value.is_valid_int():
		return 0
	var number := value.to_int()
	return number if number > 0 and number <= 2147483647 else 0


func _on_loaded() -> void:
	_apply_banner_visibility()
	_log("Did load")
	_enable_load()


func _apply_banner_visibility() -> void:
	if _banner != null:
		_banner.visible = is_visible_in_tree()


func _on_failed(error: YandexAdError) -> void:
	_log_error("Did fail to load", error)
	_dispose_banner()
	_enable_load()


func _enable_load() -> void:
	_pending = false
	_set_action_disabled(not initialized)


func _on_size_changed(ad_size: Vector2) -> void:
	_native_height = ad_size.y
	_update_reserve()


func _update_reserve() -> void:
	var display_scale := DisplayServer.screen_get_scale()
	if OS.get_name() == "Android":
		display_scale = DisplayServer.screen_get_dpi() / 160.0
	var window_transform := get_viewport().get_stretch_transform().get_scale()
	_reserve.custom_minimum_size.y = ceilf(_native_height * display_scale / window_transform.y)


func _dispose_banner() -> void:
	if _banner != null:
		_banner.dispose()
		_banner.queue_free()
		_banner = null
	_native_height = 0.0
	_update_reserve()


func _exit_tree() -> void:
	if _banner != null:
		_banner.dispose()
