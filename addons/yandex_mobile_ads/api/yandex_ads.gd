class_name YandexAds
extends RefCounted

const NATIVE_NAME: StringName = &"YandexMobileAds"


static func initialize(on_completed: Callable = Callable()) -> Error:
    var bridge := _native_bridge()
    if bridge == null:
        return ERR_UNAVAILABLE
    if not on_completed.is_valid():
        return bridge.initialize()

    var completion := func() -> void:
        if on_completed.is_valid():
            on_completed.call()
    bridge.initialization_completed.connect(completion, CONNECT_ONE_SHOT)
    var result: Error = bridge.initialize()
    if result != OK and bridge.initialization_completed.is_connected(completion):
        bridge.initialization_completed.disconnect(completion)
    return result


static func set_user_consent(value: bool) -> void:
    _apply(&"set_user_consent", [value])


static func set_location_tracking(enabled: bool) -> void:
    _apply(&"set_location_tracking", [enabled])


static func set_age_restricted(restricted: bool) -> void:
    _apply(&"set_age_restricted", [restricted])


static func enable_logging() -> void:
    _apply(&"enable_logging")


static func enable_debug_error_indicator() -> void:
    _apply(&"enable_debug_error_indicator")


static func show_debug_panel() -> void:
    _apply(&"show_debug_panel")


static func set_automatic_audio_session_management(enabled: bool) -> void:
    _apply(&"set_automatic_audio_session_management", [enabled])


static func _apply(method: StringName, arguments: Array = []) -> void:
    var bridge := _native_bridge()
    if bridge != null:
        bridge.callv(method, arguments)


static func _native_bridge() -> Object:
    if Engine.has_singleton(NATIVE_NAME):
        return Engine.get_singleton(NATIVE_NAME)
    return null
