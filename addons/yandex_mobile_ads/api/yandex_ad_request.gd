class_name YandexAdRequest
extends RefCounted

enum PreferredTheme { UNSET, LIGHT, DARK }

var ad_unit_id: String
var targeting: YandexAdTargeting = null
var parameters: Variant = null
var preferred_theme: int = PreferredTheme.UNSET


func _init(p_ad_unit_id: String) -> void:
	ad_unit_id = p_ad_unit_id

