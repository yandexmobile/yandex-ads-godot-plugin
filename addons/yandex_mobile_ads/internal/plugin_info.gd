@tool
extends RefCounted

const CONFIG_PATH := "res://addons/yandex_mobile_ads/plugin.cfg"

static var _version_loaded := false
static var _cached_version := ""


static func _package_version() -> String:
    if _version_loaded:
        return _cached_version
    _version_loaded = true
    var config := ConfigFile.new()
    if config.load(CONFIG_PATH) == OK:
        var version: Variant = config.get_value("plugin", "version", null)
        if version is String:
            _cached_version = version
    return _cached_version
