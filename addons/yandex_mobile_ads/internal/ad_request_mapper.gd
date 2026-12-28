extends RefCounted

const FLOAT32_MAX := 3.4028234663852886e38


static func _snapshot(request: YandexAdRequest, version: String) -> Dictionary:
    if request == null:
        return {}
    if request.preferred_theme not in [YandexAdRequest.PreferredTheme.UNSET, YandexAdRequest.PreferredTheme.LIGHT, YandexAdRequest.PreferredTheme.DARK]:
        return {}
    if request.parameters != null and not request.parameters is Dictionary:
        return {}
    var parameters: Dictionary = {}
    if request.parameters != null:
        for key: Variant in request.parameters:
            if not key is String or not request.parameters[key] is String:
                return {}
            parameters[key] = request.parameters[key]
    parameters["plugin_type"] = "godot"
    if version.is_empty():
        parameters.erase("plugin_version")
    else:
        parameters["plugin_version"] = version
    var result: Dictionary = {"ad_unit_id": request.ad_unit_id, "parameters": parameters, "preferred_theme": request.preferred_theme}
    if request.targeting == null:
        return result
    var targeting: Dictionary = {}
    var source: YandexAdTargeting = request.targeting
    if source.age != null:
        if not source.age is int:
            return {}
        targeting["age"] = str(source.age)
    if source.gender != null:
        if not source.gender is String:
            return {}
        targeting["gender"] = source.gender
    if source.context_query != null:
        if not source.context_query is String:
            return {}
        targeting["context_query"] = source.context_query
    if source.context_tags != null:
        if not source.context_tags is Array:
            return {}
        var tags: Array[String] = []
        for tag: Variant in source.context_tags:
            if not tag is String:
                return {}
            tags.append(tag)
        targeting["context_tags"] = tags
    if source.location != null:
        var location: YandexAdLocation = source.location
        if not _finite(location.latitude) or not _finite(location.longitude) or not _finite(location.accuracy) or absf(location.accuracy) > FLOAT32_MAX:
            return {}
        targeting["location"] = {"latitude": location.latitude, "longitude": location.longitude, "accuracy": location.accuracy}
    result["targeting"] = targeting
    return result


static func _finite(value: float) -> bool:
    return not is_nan(value) and not is_inf(value)
