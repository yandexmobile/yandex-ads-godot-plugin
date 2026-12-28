extends RefCounted

signal ad_failed_to_load(error: YandexAdError)

const NATIVE_NAME: StringName = &"YandexMobileAds"
const ErrorMapper = preload("res://addons/yandex_mobile_ads/internal/ad_error_mapper.gd")
const RequestMapper = preload("res://addons/yandex_mobile_ads/internal/ad_request_mapper.gd")
const PluginInfo = preload("res://addons/yandex_mobile_ads/internal/plugin_info.gd")

var _native: Object
var _id := 0
var _loading := false
var _request_id := 0
var _disposed := false


func _init() -> void:
    if Engine.has_singleton(NATIVE_NAME):
        _attach_native(Engine.get_singleton(NATIVE_NAME))


func _attach_native(candidate: Object) -> void:
    if _disposed or candidate == null or _native != null:
        return
    _native = candidate
    _native.fullscreen_event.connect(_on_native_event)


func load_ad(request: YandexAdRequest) -> Error:
    if _disposed:
        return ERR_UNCONFIGURED
    if _loading:
        return ERR_BUSY
    if not is_instance_valid(_native):
        return ERR_UNAVAILABLE
    if not _native.is_initialized():
        return ERR_UNCONFIGURED
    var snapshot: Dictionary = RequestMapper._snapshot(request, PluginInfo._package_version())
    if snapshot.is_empty():
        return ERR_INVALID_PARAMETER
    if _id == 0:
        _id = _native.fullscreen_create_loader(_format())
        if _id <= 0:
            _id = 0
            return ERR_UNAVAILABLE
    _loading = true
    _request_id += 1
    var result: Error = _native.fullscreen_load(_id, _request_id, snapshot)
    if result != OK:
        _loading = false
    return result


func cancel_loading() -> void:
    if not _loading:
        return
    _loading = false
    if is_instance_valid(_native):
        _native.fullscreen_cancel_loading(_id)


func dispose() -> void:
    if _disposed:
        return
    _disposed = true
    _loading = false
    var id := _id
    _id = 0
    if is_instance_valid(_native):
        _native.fullscreen_event.disconnect(_on_native_event)
        if id != 0:
            _native.fullscreen_destroy_loader(id)
    _native = null


func _notification(what: int) -> void:
    # Godot cannot call methods on this wrapper during PREDELETE.
    if what == NOTIFICATION_PREDELETE and _id != 0 and is_instance_valid(_native):
        _native.fullscreen_destroy_loader(_id)


func _on_native_event(loader_id: int, ad_id: int, event: String, data: Dictionary) -> void:
    if _id == 0 or loader_id != _id:
        return
    # A result already queued to Godot before cancel_loading() belongs to an older request; nobody will own it.
    var is_current: bool = _loading and data.get("request_id") == _request_id
    match event:
        "loaded":
            if not is_current:
                _native.fullscreen_destroy_ad(ad_id)
                return
            _loading = false
            _deliver_loaded(ad_id)
        "load_failed":
            if is_current:
                _loading = false
                ad_failed_to_load.emit(ErrorMapper._decode(data))


func _format() -> String:
    return ""


func _deliver_loaded(_ad_id: int) -> void:
    pass
