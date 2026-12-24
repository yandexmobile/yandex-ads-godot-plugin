extends VBoxContainer

signal action_availability_changed

const Style = preload("style.gd")
const MAX_LOG_ENTRIES := 40
const MAX_ENTRY_LENGTH := 1024

var initialized := false
var request_for: Callable
var build_request_controls: Callable
var _action := Button.new()
var _log_view := RichTextLabel.new()
var _entries: Array[String] = []
var _spacer := Control.new()


func _build_controls(width_field: LineEdit = null, height_field: LineEdit = null) -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_action.text = "Load ad"
	_action.custom_minimum_size.y = 40
	_action.theme_type_variation = &"AdAction"
	_set_action_disabled(not initialized)
	if build_request_controls.is_valid():
		add_child(build_request_controls.call(width_field, height_field, _action))
	else:
		_build_network_row(width_field, height_field)

	_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_spacer)
	var log_box := PanelContainer.new()
	log_box.custom_minimum_size.y = 125
	log_box.add_theme_stylebox_override(&"panel", Style.border(Style.TEXT, 5))
	_log_view.add_theme_color_override(&"default_color", Style.TEXT)
	_log_view.add_theme_font_size_override(&"normal_font_size", 14)
	_log_view.scroll_following = true
	_log_view.selection_enabled = true
	log_box.add_child(_log_view)
	add_child(log_box)


func _build_network_row(width_field: LineEdit, height_field: LineEdit) -> void:
	var row := HFlowContainer.new()
	var network := OptionButton.new()
	network.add_item("Yandex")
	network.custom_minimum_size.y = 40
	row.add_child(network)
	var ratios: Array[float] = [75.0]
	if width_field != null:
		ratios[0] = 55.0 if height_field == null else 45.0
		width_field.custom_minimum_size.y = 40
		row.add_child(width_field)
		ratios.append(15.0)
	if height_field != null:
		height_field.custom_minimum_size.y = 40
		row.add_child(height_field)
		ratios.append(15.0)
	row.add_child(_action)
	ratios.append(20.0)
	row.resized.connect(_size_controls.bind(row, ratios))
	add_child(row)


func _size_controls(row: HFlowContainer, ratios: Array[float]) -> void:
	var gap := floori(row.size.x * 0.05 / (ratios.size() - 1))
	row.add_theme_constant_override(&"h_separation", maxi(gap, 4))
	for index in ratios.size():
		var control := row.get_child(index) as Control
		control.custom_minimum_size.x = floorf(row.size.x * ratios[index] / 100.0)


func _set_action_disabled(disabled: bool) -> void:
	if _action.disabled != disabled:
		_action.disabled = disabled
		action_availability_changed.emit()


func _request(demo_id: String) -> YandexAdRequest:
	if request_for.is_valid():
		var request: YandexAdRequest = request_for.call(demo_id)
		if request != null:
			return request
	return YandexAdRequest.new(demo_id)


func _log(message: String) -> void:
	_entries.append(message.left(MAX_ENTRY_LENGTH))
	if _entries.size() > MAX_LOG_ENTRIES:
		_entries.pop_front()
	_log_view.text = "\n".join(_entries)


func _log_error(message: String, error: YandexAdError) -> void:
	var code := error_string(error.plugin_code)
	if error.origin == YandexAdError.Origin.NATIVE:
		code = "SDK"
		if error.native_code != null:
			code += " %s" % error.native_code
	_log("%s (%s): %s" % [message, code, error.description])


func _on_clicked() -> void:
	_log("Did click")


func _on_impression(raw_data: Variant) -> void:
	_log("Did track impression: %s" % str(raw_data))
