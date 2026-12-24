# Mobile Ads SDK for Godot

Try Yandex demo ads in a standalone Godot project. The sample covers sticky and inline banners, interstitial, rewarded, and app-open ads.

## Requirements

- Godot **4.7.2** with matching export templates.
- Android SDK, JDK 17, and the Gradle build template for Android. The plugin uses Mobile Ads SDK **8.8.0**.
- macOS with Xcode 27.2 or later and your app's Apple signing settings for iOS. The plugin uses Mobile Ads SDK **8.8.1**.

## Try the sample

1. Download the matching platform ZIP from [GitHub Releases](https://github.com/yandexmobile/yandex-ads-godot-plugin/releases/tag/v8.8.0). Extract the platform ZIP into the sample directory next to `project.godot`.
2. Import `project.godot`. In **Project > Project Settings > Plugins**, enable **YandexMobileAds**.
3. Follow the [Android or iOS export instructions](INSTALL.md) and run the app on your device. The desktop app lets you browse the screens.
4. Choose a format and tap **Load ad**. When an interstitial or rewarded ad is ready, tap **Show ad** and check the event log. For **AppOpen**, wait for the ready message, send the app to the background, and return. Banners appear as native overlays at the bottom of the safe area.

## Integrate the plugin

Install the same platform ZIP in your app's Godot project and enable the plugin. Attach this script to a Button and run your Android or iOS export. Apply your application's privacy choices before initializing the SDK.

```gdscript
extends Button

var _loader := YandexInterstitialAdLoader.new()
var _ad: YandexInterstitialAd
var _shown := false


func _ready() -> void:
	text = "Load ad"
	disabled = true
	YandexAds.set_user_consent(false)
	_loader.ad_loaded.connect(_loaded)
	_loader.ad_failed_to_load.connect(_failed)
	pressed.connect(_on_pressed)
	var result := YandexAds.initialize(func() -> void: disabled = false)
	if result != OK:
		text = "Initialization unavailable: " + error_string(result)


func _on_pressed() -> void:
	disabled = true
	var result := _ad.show() if _ad != null else _loader.load_ad(YandexAdRequest.new("demo-interstitial-yandex"))
	if result != OK:
		push_warning(error_string(result))
		disabled = false


func _loaded(ad: YandexInterstitialAd) -> void:
	_ad = ad
	_shown = false
	_ad.ad_shown.connect(func() -> void: _shown = true)
	_ad.ad_dismissed.connect(_reset)
	_ad.ad_failed_to_show.connect(_failed)
	text = "Show ad"
	disabled = false


func _failed(error: YandexAdError) -> void:
	push_warning(error.description)
	if _ad != null and not _shown and error.origin == YandexAdError.Origin.PLUGIN and error.plugin_code == ERR_UNAVAILABLE:
		disabled = false
		return
	_reset()


func _reset() -> void:
	if _ad != null:
		_ad.dispose()
		_ad = null
	text = "Load ad"
	disabled = false


func _exit_tree() -> void:
	_loader.dispose()
	if _ad != null:
		_ad.dispose()
```

Both mobile exports enable Yandex Mobile Mediation with test configuration. [Configure mediation for your app](INSTALL.md#mediation).

See the sample's [format scripts](demo/) for complete usage. On iOS, the AppOpen sample shows on return if the ad was ready before the app entered the background.

## Documentation and license

[Mobile Ads SDK documentation](https://ads.yandex.com/helpcenter/en/dev/) · [Mobile Ads SDK license](https://yandex.com/legal/mobileads_sdk_agreement/)
