# Yandex Mobile Ads Plugin for Godot

Integrate the Yandex Mobile Ads SDK into Godot apps for Android and iOS.

## Try the sample

1. Download the matching platform ZIP from [GitHub Releases](https://github.com/yandexmobile/yandex-ads-godot-plugin/releases/tag/v8.8.0). Extract the platform ZIP into the sample directory next to `project.godot`.
2. Import `project.godot`. In **Project > Project Settings > Plugins**, enable **YandexMobileAds**.
3. Follow the [Android or iOS export instructions](INSTALL.md) and run the app on your device. The desktop app lets you browse the screens.
4. Choose a format and tap **Load ad**. When an interstitial or rewarded ad is ready, tap **Show ad** and check the event log. For **AppOpen**, wait for the ready message, send the app to the background, and return. Banners appear as native overlays at the bottom of the safe area.

## Integration

Use Godot 4.7.2 with matching export templates.

1. Extract the same platform ZIP next to your app’s `project.godot`.
2. Enable **YandexMobileAds** under **Project > Project Settings > Plugins**.

### Android

1. Install the Android SDK and JDK 17. Set their paths in **Editor Settings > Export > Android**.
2. Select **Project > Install Android Build Template**. In the Android export preset, enable **Use Gradle Build** and configure the package name and signing.
3. Export the app. Gradle resolves the SDK automatically. See the [Android export guide](INSTALL.md#android).

### iOS

1. Use macOS with Xcode 27.2 or later. In the iOS export preset, set the bundle identifier and Team ID, then enable **Export Project Only** and the **YandexMobileAds** plugin.
2. Export the Xcode project from Godot. Open it in Xcode, resolve the Swift packages, and build with your app's signing settings. See the [iOS export guide](INSTALL.md#ios).

### Initialize the SDK

Call `YandexAds.initialize(on_completed)` and start loading ads after the callback. See the [integration example](demo/main.gd) and [mediation setup](INSTALL.md#mediation).

## Build from source

The [Godot plugin](addons/yandex_mobile_ads/) includes GDScript and editor integration. To build the [Android](native/android/) or [iOS](native/ios/) bridge locally, follow the [build instructions](BUILD.md).

## Documentation and license

[Mobile Ads SDK documentation](https://ads.yandex.com/helpcenter/en/dev/) · [Mobile Ads SDK license](https://yandex.com/legal/mobileads_sdk_agreement/)

The plugin and sample are licensed under the [Apache License 2.0](LICENSE). See [NOTICES](NOTICES) for third-party acknowledgments and [CONTRIBUTING](CONTRIBUTING) for the contributor agreement.
