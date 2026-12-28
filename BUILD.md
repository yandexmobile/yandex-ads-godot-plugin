# Build the Godot plugin from source

Run these commands from the repository root in a clean checkout. The GDScript plugin
is in `addons/yandex_mobile_ads/`. Build the native bridge for each target you need.
To use prebuilt bridges instead, follow [INSTALL.md](INSTALL.md).

## Android

Install JDK 17, Android SDK Platform 36 and Build Tools 36.1.0. Set
`ANDROID_HOME` to your SDK directory. In Godot 4.7.2, install the matching
Android build template in this project (Project > Install Android Build Template). The script uses the Gradle wrapper
and Godot release AAR from that template. Gradle resolves Mobile Ads SDK 8.8.0.

```bash
export GRADLE_USER_HOME="${GRADLE_USER_HOME:-$HOME/.gradle}"
bash scripts/build_native_android.sh --godot-template-dir "$PWD/android/build" --output-dir "$PWD/.build/android"
mkdir -p addons/yandex_mobile_ads/bin/android
cp .build/android/yandex-mobile-ads.aar addons/yandex_mobile_ads/bin/android/
```

## iOS

On macOS, install Python 3 and Xcode with the iOS 27.2 device and simulator SDKs.
Set `DEVELOPER_DIR` to Xcode's developer directory, `GODOT_SOURCE` to the
Godot 4.7.2 stable source directory and `MOBILE_ADS_SDK` to the YandexMobileAds
8.8.1 XCFramework directory. Use absolute paths.

```bash
mkdir -p .build
bash scripts/build_native_ios.sh --godot-source-dir "$GODOT_SOURCE" --sdk-xcframework "$MOBILE_ADS_SDK" --output-dir "$PWD/.build/ios"
mkdir -p ios/plugins/yandex_mobile_ads
cp -R .build/ios/YandexMobileAds.release.xcframework .build/ios/yandex_mobile_ads.gdip ios/plugins/yandex_mobile_ads/
```

Enable **YandexMobileAds** in **Project > Project Settings > Plugins**.
Follow the [platform export instructions](INSTALL.md) to run the sample on a device.
