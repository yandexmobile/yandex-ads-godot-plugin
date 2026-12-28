@tool
extends RefCounted

const PLUTIL := "/usr/bin/plutil"
const GOOGLE_KEY := "GADApplicationIdentifier"
const SKAD_KEY := "SKAdNetworkItems"
const SKAD_SOURCE := "res://addons/yandex_mobile_ads/editor/skadids.json"


static func prepare(path: String, app_id: String) -> Dictionary:
    var result := {"path": path, "staged": "", "backup": "", "original": PackedByteArray(), "error": ""}
    var directory := DirAccess.open(path.get_base_dir())
    if directory == null or directory.is_link(path.get_file()) or not FileAccess.file_exists(path):
        result["error"] = "Missing generated application Info.plist."
        return result
    var original := FileAccess.get_file_as_bytes(path)
    if original.is_empty() or _plutil(["-lint", path])["code"] != 0:
        result["error"] = "Invalid generated application Info.plist."
        return result
    var ids: Variant = JSON.parse_string(FileAccess.get_file_as_string(SKAD_SOURCE))
    if not ids is Dictionary or not ids.get("skadnetwork_ids") is Array:
        result["error"] = "Invalid bundled Yandex SKAdNetwork ID list."
        return result
    var current := _existing_skad_ids(path)
    if not current["error"].is_empty():
        result["error"] = current["error"]
        return result
    var missing := PackedStringArray()
    var seen: Dictionary = current["ids"]
    for entry in ids["skadnetwork_ids"]:
        var identifier: Variant = entry.get("skadnetwork_id") if entry is Dictionary else null
        if not _is_identifier(identifier):
            result["error"] = "Invalid bundled Yandex SKAdNetwork identifier."
            return result
        if not seen.has(identifier):
            missing.append(identifier)
            seen[identifier] = true
    var add_app_id := false
    if not app_id.is_empty():
        var app_id_type := _plutil(["-type", GOOGLE_KEY, path])
        if app_id_type["code"] == 0:
            var existing := _plutil(["-extract", GOOGLE_KEY, "raw", "-expect", "string", "-n", "-o", "-", path])
            if existing["code"] != 0 or existing["text"] != app_id:
                result["error"] = "The generated Info.plist has a conflicting Google App ID."
                return result
        else:
            add_app_id = true
    if missing.is_empty() and not add_app_id:
        return result
    var prefix := path + ".yandex-" + Crypto.new().generate_random_bytes(12).hex_encode()
    result["staged"] = prefix + ".plist"
    result["backup"] = prefix + ".backup"
    result["original"] = original
    if DirAccess.copy_absolute(path, result["staged"]) != OK or DirAccess.copy_absolute(path, result["backup"]) != OK:
        result["error"] = "Cannot stage the generated application Info.plist."
        return result
    if not missing.is_empty() and not _merge_skad(result["staged"], current["present"], missing):
        result["error"] = "Cannot merge SKAdNetwork identifiers into the generated Info.plist."
    elif add_app_id and _plutil(["-insert", GOOGLE_KEY, "-string", app_id, result["staged"]])["code"] != 0:
        result["error"] = "Cannot add the Google App ID to the generated Info.plist."
    return result


static func _existing_skad_ids(path: String) -> Dictionary:
    var ids := {}
    var result := {"ids": ids, "present": false, "error": ""}
    if _plutil(["-type", SKAD_KEY, path])["code"] != 0:
        return result
    var array := _plutil(["-extract", SKAD_KEY, "raw", "-expect", "array", "-o", "-", path])
    if array["code"] != 0 or not array["text"].strip_edges().is_valid_int():
        result["error"] = "SKAdNetworkItems must be an array of identifier dictionaries."
        return result
    result["present"] = true
    var count := int(array["text"])
    for index in range(count):
        var key := "%s.%d.SKAdNetworkIdentifier" % [SKAD_KEY, index]
        var entry := _plutil(["-extract", key, "raw", "-expect", "string", "-n", "-o", "-", path])
        var identifier: String = entry["text"]
        if entry["code"] != 0 or not _is_identifier(identifier):
            result["error"] = "Invalid identifier in SKAdNetworkItems."
            return result
        ids[identifier] = true
    return result


static func _merge_skad(path: String, present: bool, missing: PackedStringArray) -> bool:
    const ITEM := "<dict><key>SKAdNetworkIdentifier</key><string>%s</string></dict>"
    if not present:
        var entries := ""
        for identifier in missing:
            entries += ITEM % identifier
        return _plutil(["-insert", SKAD_KEY, "-xml", "<array>" + entries + "</array>", path])["code"] == 0
    # Let plutil retain the existing array and all property-list types on each entry.
    for identifier in missing:
        if _plutil(["-insert", SKAD_KEY, "-xml", ITEM % identifier, "-append", path])["code"] != 0:
            return false
    return true


static func _is_identifier(value: Variant) -> bool:
    if not value is String or value.length() != 22 or not value.ends_with(".skadnetwork"):
        return false
    for character in value.left(10):
        if not character in "abcdefghijklmnopqrstuvwxyz0123456789":
            return false
    return true


static func _plutil(arguments: PackedStringArray) -> Dictionary:
    var output := []
    var code := OS.execute(PLUTIL, arguments, output, true)
    return {"code": code, "text": "" if output.is_empty() else output[0]}
