extends RefCounted


static func _decode(data: Dictionary) -> YandexAdError:
    var origin := YandexAdError.Origin.PLUGIN
    if data.get("origin", "plugin") == "native":
        origin = YandexAdError.Origin.NATIVE
    return YandexAdError.new(
        origin,
        data.get("description", ""),
        data.get("plugin_code", OK) as Error,
        data.get("native_code"),
        data.get("ad_unit_id")
    )
