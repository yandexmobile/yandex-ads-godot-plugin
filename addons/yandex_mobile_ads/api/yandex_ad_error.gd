class_name YandexAdError
extends RefCounted

enum Origin { PLUGIN, NATIVE }

var origin: Origin = Origin.PLUGIN
var description: String = ""
var plugin_code: Error = OK
var native_code: Variant = null
var ad_unit_id: Variant = null


func _init(p_origin: Origin = Origin.PLUGIN, p_description: String = "", p_plugin_code: Error = OK, p_native_code: Variant = null, p_ad_unit_id: Variant = null) -> void:
    origin = p_origin
    description = p_description
    plugin_code = p_plugin_code
    native_code = p_native_code
    ad_unit_id = p_ad_unit_id
