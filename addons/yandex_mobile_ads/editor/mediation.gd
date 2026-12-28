@tool
extends RefCounted

const SETTINGS := "yandex_mobile_ads/mediation/"
const YANDEX_MAVEN := "https://ads.maven.yandex.net/"
const ANDROID_ALL := "com.yandex.android:mobileads-mediation:8.8.0.0"
const IOS_ALL := "YandexMobileAdsMediation"
const ANDROID_ADAPTERS := {
    "applovin": "applovin:13.6.4.1",
    "appnext": "appnext:2.7.6.473.28",
    "bidmachine": "bidmachine:3.8.0.0",
    "bigoads": "bigoads:6.2.0.1",
    "chartboost": "chartboost:9.14.1.1",
    "digitalturbine": "digitalturbine:8.4.7.3",
    "google": "google-nextgen:1.6.0.1",
    "inmobi": "inmobi:11.4.1.3",
    "ironsource": "ironsource:9.7.0.1",
    "mintegral": "mintegral:17.1.81.3",
    "moloco": "moloco:4.12.0.2",
    "mytarget": "mytarget:5.51.2.4",
    "pangle": "pangle:8.3.0.4.1",
    "startapp": "startapp:5.3.1.5",
    "unityads": "unityads:4.20.0.3",
    "vungle": "vungle:7.7.9.1",
    "zmaticoo": "zmaticoo:2.0.7.1.1",
}
const ANDROID_REPOSITORIES := {
    "appnext": "https://dl.appnext.com/",
    "bidmachine": "https://artifactory.bidmachine.io/bidmachine",
    "chartboost": "https://cboost.jfrog.io/artifactory/chartboost-ads/",
    "ironsource": "https://android-sdk.is.com/",
    "mintegral": "https://dl-maven-android.mintegral.com/repository/mbridge_android_sdk_oversea",
    "pangle": "https://artifact.bytedance.com/repository/pangle",
}
const IOS_ADAPTERS := {
    "applovin": "AppLovin",
    "bidmachine": "BidMachine",
    "bigoads": "BigoADS",
    "chartboost": "Chartboost",
    "digitalturbine": "DigitalTurbine",
    "google": "Google",
    "inmobi": "InMobi",
    "ironsource": "IronSource",
    "mintegral": "Mintegral",
    "moloco": "Moloco",
    "mytarget": "MyTarget",
    "pangle": "Pangle",
    "startapp": "StartApp",
    "unityads": "UnityAds",
    "vungle": "Vungle",
    "zmaticoo": "zMaticoo",
}

enum Mode { DISABLED, ALL, SELECTED }


static func register_settings() -> void:
    _register("mode", Mode.DISABLED, PROPERTY_HINT_ENUM, "Disabled,All,Selected")
    for platform in ["android", "ios"]:
        _register(platform + "/google_app_id", "")
        var adapters := ANDROID_ADAPTERS if platform == "android" else IOS_ADAPTERS
        for network in adapters:
            _register(platform + "/" + network, false)


static func _register(key: String, initial: Variant, hint := PROPERTY_HINT_NONE, hint_string := "") -> void:
    var setting := SETTINGS + key
    if not ProjectSettings.has_setting(setting):
        ProjectSettings.set_setting(setting, initial)
    ProjectSettings.set_initial_value(setting, initial)
    ProjectSettings.add_property_info({
        "name": setting, "type": typeof(initial), "hint": hint, "hint_string": hint_string,
    })
    ProjectSettings.set_as_basic(setting, true)


static func read(platform: String) -> Dictionary:
    var android := platform == "android"
    var mode: Variant = ProjectSettings.get_setting(SETTINGS + "mode", Mode.DISABLED)
    var result := {
        "dependencies": PackedStringArray(),
        "repositories": PackedStringArray([YANDEX_MAVEN]) if android else PackedStringArray(),
        "products": PackedStringArray(),
        "app_id": "",
        "error": "",
    }
    if not mode is int:
        result["error"] = "Invalid Yandex Mobile Ads mediation mode."
        return result
    if mode == Mode.DISABLED:
        return result
    var adapters := ANDROID_ADAPTERS if android else IOS_ADAPTERS
    var selected := PackedStringArray()
    if mode == Mode.ALL:
        selected = PackedStringArray(adapters.keys())
    elif mode == Mode.SELECTED:
        for network in adapters:
            if ProjectSettings.get_setting(SETTINGS + platform + "/" + network, false) == true:
                selected.append(network)
    else:
        result["error"] = "Invalid Yandex Mobile Ads mediation mode."
        return result
    if "google" in selected:
        var app_id: Variant = ProjectSettings.get_setting(SETTINGS + platform + "/google_app_id", "")
        var pattern := RegEx.create_from_string("\\Aca-app-pub-[0-9]{16}~[0-9]{10}\\z")
        if not app_id is String or pattern.search(app_id) == null:
            result["error"] = "Set a valid Google App ID for " + platform + " mediation in Project Settings."
            return result
        result["app_id"] = app_id
    if android:
        for network in selected:
            if ANDROID_REPOSITORIES.has(network):
                result["repositories"].append(ANDROID_REPOSITORIES[network])
            if mode == Mode.SELECTED:
                result["dependencies"].append("com.yandex.ads.mediation:mobileads-" + adapters[network])
        if mode == Mode.ALL:
            result["dependencies"].append(ANDROID_ALL)
    elif mode == Mode.ALL:
        result["products"].append(IOS_ALL)
    else:
        for network in selected:
            result["products"].append(adapters[network] + "YandexMobileAdsAdapters")
    return result
