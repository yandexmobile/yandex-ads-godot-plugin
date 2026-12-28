extends RefCounted

signal ad_shown
signal ad_failed_to_show(error: YandexAdError)
signal ad_dismissed
signal ad_clicked
signal ad_impression(raw_data: Variant)

enum _State { READY, SHOWING, FINISHED, DISPOSED }

const ErrorMapper = preload("res://addons/yandex_mobile_ads/internal/ad_error_mapper.gd")

# Keeps a wrapper alive from an accepted show() until its terminal event, so callers may drop their reference
# right after show() and still receive ad_dismissed and ad_rewarded.
class _Presentations:
    extends RefCounted
    var _ads := {}

    func hold(ad: RefCounted, id: int) -> void:
        _ads[id] = ad

    func release_later(id: int) -> void:
        # Deferred so the last reference is never dropped while the wrapper's own method is still running.
        if _ads.has(id):
            _release.call_deferred(id)

    func _release(id: int) -> void:
        var ad: RefCounted = _ads.get(id)
        if ad != null and not ad._is_showing():
            _ads.erase(id)


static var _presentations := _Presentations.new()

var _native: Object
var _id := 0
var _state := _State.READY


func _init(native: Object = null, ad_id: int = 0) -> void:
    if native == null:
        return
    _native = native
    _id = ad_id
    _native.fullscreen_event.connect(_on_native_event)


func show() -> Error:
    if _state == _State.DISPOSED:
        return ERR_UNCONFIGURED
    if _state != _State.READY:
        return ERR_ALREADY_IN_USE
    if not is_instance_valid(_native) or _id <= 0:
        return ERR_UNAVAILABLE
    var result: Error = _native.fullscreen_show(_id)
    if result == OK:
        _state = _State.SHOWING
        _presentations.hold(self, _id)
    return result


func dispose() -> void:
    if _state == _State.DISPOSED:
        return
    _state = _State.DISPOSED
    var id := _id
    _id = 0
    if is_instance_valid(_native):
        _native.fullscreen_event.disconnect(_on_native_event)
        _native.fullscreen_destroy_ad(id)
    _native = null
    _presentations.release_later(id)


func _notification(what: int) -> void:
    # Godot cannot call methods on this wrapper during PREDELETE.
    if what == NOTIFICATION_PREDELETE and _id != 0 and is_instance_valid(_native):
        _native.fullscreen_destroy_ad(_id)


func _on_native_event(_loader_id: int, ad_id: int, event: String, data: Dictionary) -> void:
    if ad_id != _id or _state == _State.DISPOSED:
        return
    match event:
        "shown":
            ad_shown.emit()
        "show_failed":
            var retryable: bool = _state == _State.SHOWING and data.get("retryable", false)
            _state = _State.READY if retryable else _State.FINISHED
            _presentations.release_later(_id)
            ad_failed_to_show.emit(ErrorMapper._decode(data))
        "dismissed":
            _state = _State.FINISHED
            _presentations.release_later(_id)
            ad_dismissed.emit()
        "clicked":
            ad_clicked.emit()
        "impression":
            ad_impression.emit(data.get("raw_data"))
        _:
            _on_format_event(event, data)


func _is_showing() -> bool:
    return _state == _State.SHOWING


func _on_format_event(_event: String, _data: Dictionary) -> void:
    pass
