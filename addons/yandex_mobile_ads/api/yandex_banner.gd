class_name YandexBanner
extends Node

signal ad_loaded()
signal ad_failed_to_load(error: YandexAdError)
signal ad_clicked()
signal ad_impression(raw_data: Variant)
signal ad_size_changed(size: Vector2)

enum Position { TOP_CENTER, BOTTOM_CENTER }

@export var ad_size: YandexBannerAdSize
@export var position: Position = Position.BOTTOM_CENTER:
    set(value):
        position = value
        if _session != null:
            _session.set_position(value)
@export var visible: bool = true:
    set(value):
        visible = value
        if _session != null:
            _session.set_visible(value and is_inside_tree())

const Session = preload("../internal/banner/session.gd")
var _session: RefCounted


func _init() -> void:
    _session = Session.new(self)


func load_ad(request: YandexAdRequest) -> Error:
    return _session.load_ad(request)


func show() -> void:
    visible = true


func hide() -> void:
    visible = false


func dispose() -> void:
    _session.dispose()


func _notification(what: int) -> void:
    if _session == null:
        return
    if what == NOTIFICATION_EXIT_TREE:
        _session.set_visible(false)
        _release_if_outside_tree.call_deferred()
    elif what == NOTIFICATION_ENTER_TREE:
        _session.set_visible(visible)
    elif what == NOTIFICATION_PREDELETE:
        _session.dispose()


func _release_if_outside_tree() -> void:
    # Synchronous reparent leaves and re-enters the tree in the same operation.
    if not is_inside_tree():
        _session.release()
