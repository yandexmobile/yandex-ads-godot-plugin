@tool
extends EditorExportPlugin


const ANDROID_AAR := "res://addons/yandex_mobile_ads/bin/android/yandex-mobile-ads.aar"
const PluginInfo = preload("res://addons/yandex_mobile_ads/internal/plugin_info.gd")
const SDK_DEPENDENCY := "com.yandex.android:mobileads:8.8.0"

const IOS_PLUGIN_OPTION := "plugins/YandexMobileAds"
const IOS_SPM_PROJECT := "res://addons/yandex_mobile_ads/editor/ios_spm_project.gd"


var _mediation: Script


func _init(mediation: Script) -> void:
    _mediation = mediation


func _get_name() -> String:
    return "YandexMobileAds"


func _supports_platform(platform: EditorExportPlatform) -> bool:
    return platform is EditorExportPlatformAndroid or platform is EditorExportPlatformIOS


func _export_begin(features: PackedStringArray, _is_debug: bool, _path: String, _flags: int) -> void:
    if "android" in features:
        var configuration := _android_mediation()
        if not configuration["error"].is_empty():
            _report_error(configuration["error"])
    if not FileAccess.file_exists(PluginInfo.CONFIG_PATH):
        push_error("Yandex Mobile Ads plugin.cfg is missing: " + PluginInfo.CONFIG_PATH)
        return
    add_file(
        PluginInfo.CONFIG_PATH,
        FileAccess.get_file_as_bytes(PluginInfo.CONFIG_PATH),
        false
    )


func _end_generate_apple_embedded_project(path: String, _will_build_archive: bool) -> void:
    if not get_export_platform() is EditorExportPlatformIOS or get_option(IOS_PLUGIN_OPTION) != true:
        return
    var app_name := path.get_file().get_basename()
    var project := path.get_base_dir().path_join(app_name + ".xcodeproj/project.pbxproj")
    var configuration: Dictionary = _mediation.read("ios")
    var error: String = configuration["error"]
    if error.is_empty():
        var helper := load(IOS_SPM_PROJECT)
        var plist := path.get_base_dir().path_join(app_name).path_join(app_name + "-Info.plist")
        error = helper.configure(project, app_name, configuration["products"], plist, configuration["app_id"]) if helper != null else "Missing iOS project helper."
    if not error.is_empty():
        _report_error(error)


func _report_error(error: String) -> void:
    get_export_platform().add_message(EditorExportPlatform.EXPORT_MESSAGE_ERROR, "Yandex Mobile Ads", error)
    push_error("Yandex Mobile Ads export: " + error)


func _get_android_libraries(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
    if not FileAccess.file_exists(ANDROID_AAR):
        push_error("Yandex Mobile Ads Android AAR is missing. Build it and run prepare_sample.py --android-aar before Gradle export: " + ANDROID_AAR)
    return PackedStringArray([ANDROID_AAR])


func _get_android_dependencies(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
    return PackedStringArray([SDK_DEPENDENCY]) + _android_mediation()["dependencies"]


func _get_android_dependencies_maven_repos(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
    return _android_mediation()["repositories"]


func _get_android_manifest_application_element_contents(_platform: EditorExportPlatform, _debug: bool) -> String:
    var app_id: String = _android_mediation()["app_id"]
    if app_id.is_empty():
        return ""
    return '<meta-data android:name="com.google.android.gms.ads.APPLICATION_ID" android:value="%s" />' % app_id


func _android_mediation() -> Dictionary:
    return _mediation.read("android")
