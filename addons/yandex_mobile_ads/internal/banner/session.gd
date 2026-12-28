extends RefCounted

const RequestMapper = preload("../ad_request_mapper.gd")
const PluginInfo = preload("../plugin_info.gd")
const AdError = preload("../../api/yandex_ad_error.gd")

enum State { EMPTY, LOADING, LOADED, DISPOSED }

var _owner: WeakRef
var _id: String
var _native: Object
var _state := State.EMPTY
var _generation := 0
var _size := Vector2.ZERO
var _unit: Variant = null


func _init(owner: Node) -> void:
    _owner = weakref(owner)
    _id = str(owner.get_instance_id())
    if Engine.has_singleton("YandexMobileAds"):
        _attach_native(Engine.get_singleton("YandexMobileAds"))


func _attach_native(native: Object) -> void:
    release()
    _native = native


func load_ad(request: YandexAdRequest) -> Error:
    if _state == State.DISPOSED:
        return ERR_UNCONFIGURED
    if not is_instance_valid(_native):
        return ERR_UNAVAILABLE
    var owner: Node = _owner.get_ref()
    if owner == null or not owner.is_inside_tree():
        return ERR_UNAVAILABLE
    if _state == State.LOADING:
        return ERR_BUSY
    if owner.ad_size == null or not owner.ad_size._is_valid():
        return ERR_INVALID_PARAMETER
    if owner.position not in [0, 1]:
        return ERR_INVALID_PARAMETER
    var request_data := RequestMapper._snapshot(request, PluginInfo._package_version())
    if request_data.is_empty():
        return ERR_INVALID_PARAMETER
    release()
    _state = State.LOADING
    _unit = request.ad_unit_id
    _size = Vector2.ZERO
    var size_data := {
        "mode": owner.ad_size._mode_name(),
        "width": owner.ad_size.width,
        "max_height": owner.ad_size.max_height,
    }
    _native.banner_event.connect(_event)
    var result: int = _native.banner_load(
        _id, _generation, request_data, size_data, owner.position, owner.visible
    )
    if result != OK:
        release()
    return result as Error


func set_position(position: int) -> void:
    if _state in [State.LOADING, State.LOADED] and is_instance_valid(_native):
        _native.banner_set_position(_id, _generation, position)


func set_visible(visible: bool) -> void:
    if _state in [State.LOADING, State.LOADED] and is_instance_valid(_native):
        _native.banner_set_visible(_id, _generation, visible)


func _eligible(generation: int) -> bool:
    var owner: Node = _owner.get_ref()
    return (
        _state in [State.LOADING, State.LOADED] and generation == _generation
        and owner != null and owner.is_inside_tree()
    )


func _event(id: String, generation: int, kind: String, data: Dictionary) -> void:
    if id != _id or not _eligible(generation):
        return
    var owner: Node = _owner.get_ref()
    if kind == "size_changed":
        var size := Vector2(data.get("width", 0), data.get("height", 0))
        if not size.is_finite() or size.x <= 0 or size.y <= 0:
            _fail(AdError.new(AdError.Origin.PLUGIN, "Invalid native banner size", ERR_INVALID_DATA))
        elif size != _size:
            _size = size
            owner.ad_size_changed.emit(size)
    elif kind == "loaded" and _state == State.LOADING:
        _state = State.LOADED
        owner.ad_loaded.emit()
    elif kind == "failed" and _state == State.LOADING:
        _fail(AdError.new(AdError.Origin.NATIVE, data["description"], OK, data.get("native_code"), _unit))
    elif kind == "plugin_failed":
        _fail(AdError.new(AdError.Origin.PLUGIN, data["description"], int(data["plugin_code"])))
    elif kind == "clicked" and _state == State.LOADED:
        owner.ad_clicked.emit()
    elif kind == "impression" and _state == State.LOADED:
        owner.ad_impression.emit(data.get("raw_data"))


func _fail(error: YandexAdError) -> void:
    release()
    var owner: Node = _owner.get_ref()
    if owner != null:
        owner.ad_failed_to_load.emit(error)


func release() -> void:
    if _state == State.DISPOSED:
        return
    var active := _state in [State.LOADING, State.LOADED]
    var generation := _generation
    _generation += 1
    _state = State.EMPTY
    if is_instance_valid(_native):
        if _native.banner_event.is_connected(_event):
            _native.banner_event.disconnect(_event)
        if active:
            _native.banner_dispose(_id, generation)


func dispose() -> void:
    release()
    _state = State.DISPOSED
    _native = null
