extends Control

const Style = preload("style.gd")
const StickyBanner = preload("banner_screen.gd")
const Interstitial = preload("interstitial_screen.gd")
const Rewarded = preload("rewarded_screen.gd")
const AppOpen = preload("app_open_screen.gd")

const ROUTES := ["Settings", "Sticky Banner", "Inline Banner", "Interstitial", "Rewarded", "AppOpen"]
const HOME := "Yandex Mobile Ads"

class InitializationEvents extends RefCounted:
	signal completed


static var _initialization_events := InitializationEvents.new()
static var _bridge_available := false
static var _init_requested := false
static var _initialized := false
static var _status := ""
static var _consent := false
static var _location := false
static var _age_restricted := false
static var _logging := false
static var _indicator := false

var _layout := VBoxContainer.new()
var _header := HBoxContainer.new()
var _title := Label.new()
var _back := Button.new()
var _debug := Button.new()
var _body := ScrollContainer.new()
var _page: Control
var _screen := HOME
var _status_label: Label


func _ready() -> void:
	get_tree().quit_on_go_back = false
	theme = Style.make_theme()
	var background := ColorRect.new()
	background.color = Style.BACKGROUND
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	add_child(_layout)
	_layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layout.add_theme_constant_override(&"separation", 0)
	var header := PanelContainer.new()
	var header_style := StyleBoxFlat.new()
	header_style.bg_color = Style.HEADER
	header_style.content_margin_left = 10
	header_style.content_margin_right = 10
	header.add_theme_stylebox_override(&"panel", header_style)
	header.custom_minimum_size.y = 56
	_layout.add_child(header)
	header.add_child(_header)

	_back.text = "‹ Back"
	_back.pressed.connect(_go_back)
	_header.add_child(_back)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.add_theme_font_size_override(&"font_size", 18)
	_header.add_child(_title)
	_debug.text = "Debug panel"
	if OS.has_feature("android"):
		_debug.theme_type_variation = &"AndroidDebugAction"
		_debug.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_debug.custom_minimum_size.y = 36
	_debug.pressed.connect(YandexAds.show_debug_panel)
	_header.add_child(_debug)

	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_body.follow_focus = true
	_layout.add_child(_body)
	get_viewport().size_changed.connect(_apply_safe_area)
	_apply_safe_area()
	if not _initialized:
		_initialization_events.completed.connect(_on_initialized, CONNECT_ONE_SHOT)
	_initialize()
	_debug.disabled = not _bridge_available
	_show_home()


func _initialize() -> void:
	if _init_requested:
		return
	_init_requested = true
	YandexAds.set_user_consent(_consent)
	YandexAds.set_location_tracking(_location)
	YandexAds.set_age_restricted(_age_restricted)
	_status = "Initializing Mobile Ads…"
	var result := YandexAds.initialize(_finish_initialization)
	_bridge_available = result != ERR_UNAVAILABLE
	if result == ERR_UNAVAILABLE:
		_status = "Mobile Ads is available in Android and iOS exports with the native plugin."
	elif result != OK:
		_status = "Initialization rejected: " + error_string(result)


static func _finish_initialization() -> void:
	_initialized = true
	_status = ""
	_initialization_events.completed.emit()


func _on_initialized() -> void:
	if is_instance_valid(_status_label):
		_status_label.hide()
	if is_instance_valid(_page) and _screen in ROUTES.slice(1):
		_page.initialized = true
		if _screen in ["Sticky Banner", "Inline Banner"]:
			_page._enable_load()
		else:
			_page._refresh_controls()


func _show_home() -> void:
	var menu := VBoxContainer.new()
	menu.add_theme_constant_override(&"separation", 20)
	for title in ROUTES:
		var button := Button.new()
		button.text = title
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size.y = 42
		button.pressed.connect(_show_route.bind(title))
		menu.add_child(button)
	_open(HOME, menu, 16, 15)


func _configure_ad_screen(_screen: VBoxContainer, _route: String) -> void:
	pass


func _show_route(route: String) -> void:
	if route == "Settings":
		_open(route, _settings(), 16, 15)
		return
	var screen: VBoxContainer
	match route:
		"Sticky Banner", "Inline Banner":
			screen = StickyBanner.new()
			screen.inline = route == "Inline Banner"
		"Interstitial":
			screen = Interstitial.new()
		"Rewarded":
			screen = Rewarded.new()
		"AppOpen":
			screen = AppOpen.new()
	screen.initialized = _initialized
	_configure_ad_screen(screen, route)
	_open(route, screen, 10, 10)


func _settings() -> VBoxContainer:
	var settings := VBoxContainer.new()
	settings.add_theme_constant_override(&"separation", 4)
	var config := ConfigFile.new()
	var version := "Unavailable"
	if config.load("res://addons/yandex_mobile_ads/plugin.cfg") == OK:
		version = str(config.get_value("plugin", "version", version))
	var label := Label.new()
	label.text = "Plugin version: " + version
	label.add_theme_font_size_override(&"font_size", 14)
	settings.add_child(label)
	_add_switch(settings, "User consent", _consent, func(value: bool) -> void:
		_consent = value
		YandexAds.set_user_consent(value)
	)
	_add_switch(settings, "Location consent", _location, func(value: bool) -> void:
		_location = value
		YandexAds.set_location_tracking(value)
	)
	_add_switch(settings, "Age restricted user", _age_restricted, func(value: bool) -> void:
		_age_restricted = value
		YandexAds.set_age_restricted(value)
	)
	_add_enable(settings, "Logging", _logging, func() -> void:
		YandexAds.enable_logging()
		_logging = true
	)
	_add_enable(settings, "Debug error indicator", _indicator, func() -> void:
		YandexAds.enable_debug_error_indicator()
		_indicator = true
	)
	return settings


func _add_switch(settings: VBoxContainer, title: String, checked: bool, toggle: Callable) -> void:
	var button := CheckButton.new()
	button.text = title
	button.custom_minimum_size.y = 40
	button.button_pressed = checked
	button.disabled = not _bridge_available
	button.add_theme_font_size_override(&"font_size", 14)
	button.toggled.connect(toggle)
	settings.add_child(button)


func _add_enable(settings: VBoxContainer, title: String, enabled: bool, action: Callable) -> void:
	var button := Button.new()
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size.y = 40
	button.text = title + (" · Enabled" if enabled else " · Enable")
	button.disabled = enabled or not _bridge_available
	button.add_theme_font_size_override(&"font_size", 14)
	button.pressed.connect(func() -> void:
		action.call()
		button.text = title + " · Enabled"
		button.disabled = true
	)
	settings.add_child(button)


func _open(title: String, page: Control, inset: int, vertical: int) -> void:
	for child in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	_screen = title
	_page = page
	_title.text = title
	_back.visible = title != HOME
	_debug.visible = title == HOME
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side in [&"margin_left", &"margin_right"]:
		margin.add_theme_constant_override(side, inset)
	for side in [&"margin_top", &"margin_bottom"]:
		margin.add_theme_constant_override(side, vertical)
	_body.add_child(margin)
	_body.scroll_vertical = 0
	var content := VBoxContainer.new()
	margin.add_child(content)
	_status_label = Label.new()
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.text = _status
	_status_label.visible = not _status.is_empty()
	content.add_child(_status_label)
	content.add_child(page)


func _apply_safe_area() -> void:
	if not OS.has_feature("mobile"):
		return
	var safe := DisplayServer.get_display_safe_area()
	var screen_size := DisplayServer.screen_get_size()
	var scale_factor := get_viewport().get_stretch_transform().get_scale()
	_layout.offset_left = safe.position.x / scale_factor.x
	_layout.offset_top = safe.position.y / scale_factor.y
	_layout.offset_right = (safe.end.x - screen_size.x) / scale_factor.x
	_layout.offset_bottom = (safe.end.y - screen_size.y) / scale_factor.y


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_go_back()


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_go_back()


func _go_back() -> void:
	if _screen != HOME:
		_show_home()
