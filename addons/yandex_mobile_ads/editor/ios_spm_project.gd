@tool
extends RefCounted

const PLUTIL := "/usr/bin/plutil"
const SDK_URL := "https://github.com/yandexmobile/yandex-ads-sdk-ios"
const MEDIATION_URL := "https://github.com/yandexmobile/yandex-ads-sdk-mediation-ios"
const SDK_PRODUCT := "YandexMobileAds"
const SDK_REQUIREMENT := {"kind": "exactVersion", "version": "8.8.1"}


## Returns an error message on failure. Only the exact generated project is edited.
static func configure(
    path: String, app_name: String, products := PackedStringArray(), plist_path := "", app_id := ""
) -> String:
    var directory := DirAccess.open(path.get_base_dir())
    if directory == null or directory.is_link(path.get_file()) or not FileAccess.file_exists(path):
        return "Cannot read the generated Xcode project: " + path
    var original := FileAccess.get_file_as_bytes(path)
    var output := []
    if OS.execute(PLUTIL, ["-convert", "json", "-o", "-", path], output, true) != 0:
        return "Cannot read the generated project as a property list."
    var project: Variant = JSON.parse_string(output[0])
    if not project is Dictionary:
        return "Invalid generated Xcode project."
    # Godot decodes JSON numbers as floats. Refuse projects that cannot round-trip
    # their plist value types. The Godot template generates an OpenStep plist.
    if not _can_round_trip(project):
        return "The Xcode project contains property-list values that cannot be preserved."
    var updated: Dictionary = project.duplicate(true)
    var error := _link_products(updated, app_name, products)
    if not error.is_empty():
        return error
    return _write_project(path, original, updated, project != updated, plist_path, app_id)


static func _can_round_trip(value: Variant) -> bool:
    if value is String or value is bool:
        return true
    if value is Dictionary:
        value = value.values()
    if not value is Array:
        return false
    for child in value:
        if not _can_round_trip(child):
            return false
    return true


static func _link_products(project: Dictionary, app_name: String, products: PackedStringArray) -> String:
    var objects: Variant = project.get("objects")
    var project_id: Variant = project.get("rootObject")
    if not objects is Dictionary or not project_id is String:
        return "Invalid Xcode project object graph."
    var root := _object(objects, project_id, "PBXProject")
    var targets: Variant = root.get("targets")
    if not targets is Array:
        return "Missing Xcode application target list."
    var app_ids: Array[String] = []
    for target_id in targets:
        var target := _object(objects, target_id)
        if target.is_empty():
            return "Invalid Xcode target reference."
        if target.get("isa") != "PBXNativeTarget":
            continue
        if target.get("name") == app_name and target.get("productType") == "com.apple.product-type.application":
            app_ids.append(target_id)
    if app_ids.size() != 1:
        return "Expected one Xcode application target named " + app_name
    var app_id := app_ids[0]
    var app: Dictionary = objects[app_id]
    var phases: Variant = app.get("buildPhases")
    if not phases is Array:
        return "Missing application build phases."
    var frameworks: Array[Dictionary] = []
    for phase_id in phases:
        var phase := _object(objects, phase_id)
        if phase.is_empty():
            return "Invalid application build phase reference."
        if phase.get("isa") == "PBXFrameworksBuildPhase":
            frameworks.append(phase)
    if frameworks.size() != 1 or not frameworks[0].get("files") is Array:
        return "Expected one application Frameworks build phase."
    var links: Array = frameworks[0]["files"]
    var error := _attach(root, app, links, objects, app_id, SDK_URL, PackedStringArray([SDK_PRODUCT]))
    if not error.is_empty():
        return error
    for id in app.get("packageProductDependencies", []):
        var product := _object(objects, id, "XCSwiftPackageProductDependency")
        var owner := _object(objects, product.get("package"), "XCRemoteSwiftPackageReference")
        if owner.is_empty():
            continue
        var url: Variant = owner.get("repositoryURL")
        var name: Variant = product.get("productName")
        if not url is String or not name is String:
            return "Invalid application Swift package product or repository URL."
        if _package_identity(url) == _package_identity(MEDIATION_URL):
            var managed: bool = name == "YandexMobileAdsMediation" or name.ends_with("YandexMobileAdsAdapters")
            if managed and not name in products:
                return "The generated app already links a different Yandex Mobile Ads mediation selection."
    if products.is_empty():
        return ""
    return _attach(root, app, links, objects, app_id, MEDIATION_URL, products)


static func _attach(
    root: Dictionary, app: Dictionary, links: Array, objects: Dictionary, app_id: String,
    package_url: String, expected_products: PackedStringArray
) -> String:
    var packages: Variant = root.get("packageReferences", [])
    var products: Variant = app.get("packageProductDependencies", [])
    if not packages is Array or not products is Array:
        return "Invalid Xcode Swift package lists."
    var package_id := ""
    var expected_identity := _package_identity(package_url)
    for id in packages:
        var package := _object(objects, id)
        if package.get("isa") == "XCLocalSwiftPackageReference":
            var local_path: Variant = package.get("relativePath")
            if not local_path is String or local_path.is_empty():
                return "Invalid Xcode local Swift package reference."
            if _package_identity(local_path) == expected_identity:
                return "Conflicting local Swift package: " + expected_identity
            continue
        var url: Variant = package.get("repositoryURL")
        if package.get("isa") != "XCRemoteSwiftPackageReference" or not url is String:
            return "Invalid Xcode Swift package reference."
        if _package_identity(url) != expected_identity:
            continue
        if url.to_lower().trim_suffix("/").trim_suffix(".git") != package_url or not package_id.is_empty() or package.get("requirement") != SDK_REQUIREMENT:
            return "Conflicting Swift package reference or version: " + expected_identity
        package_id = id

    var product_refs := {}
    for id in products:
        var product := _object(objects, id, "XCSwiftPackageProductDependency")
        if product.is_empty():
            return "Invalid application Swift package product reference."
        var name: Variant = product.get("productName")
        if not name in expected_products:
            continue
        if package_id.is_empty() or product_refs.has(name) or product.get("package") != package_id:
            return "Conflicting Swift package product: " + str(name)
        product_refs[name] = id

    var linked := {}
    for id in links:
        var build_file := _object(objects, id, "PBXBuildFile")
        if build_file.is_empty():
            return "Invalid application Frameworks file reference."
        if not build_file.has("productRef"):
            continue
        var ref: Variant = build_file["productRef"]
        var product := _object(objects, ref, "XCSwiftPackageProductDependency")
        if product.is_empty():
            return "Invalid Frameworks Swift package product reference."
        var name: Variant = product.get("productName")
        if not name in expected_products:
            continue
        if linked.has(name) or ref != product_refs.get(name):
            return "Conflicting Frameworks link: " + str(name)
        linked[name] = true

    if package_id.is_empty():
        package_id = _new_id(objects, app_id, expected_identity + "/package")
        if package_id.is_empty():
            return "Conflicting Xcode package identifier: " + expected_identity
        objects[package_id] = {"isa": "XCRemoteSwiftPackageReference", "repositoryURL": package_url, "requirement": SDK_REQUIREMENT}
        packages.append(package_id)
        root["packageReferences"] = packages
    for name in expected_products:
        if linked.has(name):
            continue
        var product_id: String = product_refs.get(name, "")
        if product_id.is_empty():
            product_id = _new_id(objects, app_id, name + "/product")
            if product_id.is_empty():
                return "Conflicting Xcode product identifier: " + name
            objects[product_id] = {"isa": "XCSwiftPackageProductDependency", "package": package_id, "productName": name}
            products.append(product_id)
            app["packageProductDependencies"] = products
        var link_id := _new_id(objects, app_id, name + "/link")
        if link_id.is_empty():
            return "Conflicting Xcode link identifier: " + name
        objects[link_id] = {"isa": "PBXBuildFile", "productRef": product_id}
        links.append(link_id)
    return ""


static func _package_identity(location: String) -> String:
    return location.to_lower().trim_suffix("/").trim_suffix(".git").get_file()


static func _object(objects: Dictionary, id: Variant, kind: String = "") -> Dictionary:
    if not id is String:
        return {}
    var object: Variant = objects.get(id)
    if object is Dictionary and object.get("isa") is String and (kind.is_empty() or object.get("isa") == kind):
        return object
    return {}


static func _new_id(objects: Dictionary, app_id: String, component: String) -> String:
    var id := (SDK_PRODUCT + app_id + component).sha256_text().left(24).to_upper()
    return "" if objects.has(id) else id


static func _write_project(
    path: String, original: PackedByteArray, project: Dictionary, project_changed: bool,
    plist_path: String, app_id: String
) -> String:
    var plist := {"path": "", "staged": "", "backup": "", "original": PackedByteArray(), "error": ""}
    if not plist_path.is_empty():
        var helper := load("res://addons/yandex_mobile_ads/editor/ios_app_plist.gd")
        if helper == null:
            return "Missing application Info.plist helper."
        plist = helper.prepare(plist_path, app_id)
    var error: String = plist["error"]
    var json_path := ""
    var staged := ""
    if error.is_empty() and project_changed:
        var prefix := path + ".yandex-" + Crypto.new().generate_random_bytes(12).hex_encode()
        json_path = prefix + ".json"
        staged = prefix + ".plist"
        error = _stage_project(project, json_path, staged)
    if error.is_empty():
        if FileAccess.get_file_as_bytes(path) != original or (
            not plist["staged"].is_empty() and FileAccess.get_file_as_bytes(plist_path) != plist["original"]
        ):
            error = "The generated Xcode project or Info.plist changed during configuration."
        else:
            error = _commit_project(staged, path, plist)
    for temporary: String in [json_path, staged, plist["staged"], plist["backup"]]:
        if not temporary.is_empty() and FileAccess.file_exists(temporary):
            DirAccess.remove_absolute(temporary)
    return error


static func _stage_project(project: Dictionary, json_path: String, staged: String) -> String:
    var file := FileAccess.open(json_path, FileAccess.WRITE)
    if file == null:
        return "Cannot create a temporary Xcode project file."
    file.store_string(JSON.stringify(project))
    file.close()
    if OS.execute(PLUTIL, ["-convert", "xml1", "-o", staged, json_path]) != 0:
        return "Cannot serialize the updated Xcode project."
    return ""


static func _commit_project(staged: String, path: String, plist: Dictionary) -> String:
    var plist_changed: bool = not plist["staged"].is_empty()
    if plist_changed and DirAccess.rename_absolute(plist["staged"], plist["path"]) != OK:
        return "Cannot replace the generated application Info.plist."
    if not staged.is_empty() and DirAccess.rename_absolute(staged, path) != OK:
        if plist_changed and DirAccess.rename_absolute(plist["backup"], plist["path"]) != OK:
            var backup: String = plist["backup"]
            plist["backup"] = ""
            return "Cannot restore the generated Info.plist. Original saved at " + backup
        return "Cannot replace the generated Xcode project."
    return ""
