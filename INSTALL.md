# Export and maintain the plugin

The commands below run from the project directory. Set `GODOT_BIN` to the Godot 4.7.2 executable. Set the bundle/package identifier and signing credentials in the export preset for the app you own.

## Android

Install the matching Android build template with **Project > Install Android Build Template**. Set the Java SDK path to JDK 17 and the Android SDK path in **Editor Settings > Export > Android**. In the **Android** export preset, select **Use Gradle Build**, set **Unique Name** and configure the debug signing keystore (enable **Signed**). Gradle resolves Mobile Ads SDK 8.8.0 from the Yandex Maven repository.

```sh
"$GODOT_BIN" --headless --path . --editor --import --quit
"$GODOT_BIN" --headless --path . --export-debug Android "$PWD/MobileAdsSample.apk"
adb install -r "$PWD/MobileAdsSample.apk"
```

## iOS

Set your bundle identifier and Team ID in the **iOS** export preset. Enable **Export Project Only** and the **YandexMobileAds** iOS plugin in that preset. Export from Godot on macOS with Xcode 27.2 or later.

```sh
"$GODOT_BIN" --headless --path . --editor --import --quit
"$GODOT_BIN" --headless --path . --export-release iOS "$PWD/MobileAdsSample.zip"
open MobileAdsSample.xcodeproj
```

Godot export adds the `YandexMobileAds` 8.8.1 Swift package product to the app target and merges the bundled Yandex SKAdNetwork identifiers into the generated app plist. Resolve Swift packages in Xcode. If Godot reports a Mobile Ads export error, fix the reported conflict and export again before building. Configure signing for your team and run the generated app target on your device from Xcode.

## Mediation

The sample is ready to export with **All** and Google's example App IDs. To use Yandex Mobile Mediation in your own app:

1. Open **Project > Project Settings > General > Yandex Mobile Ads > Mediation**. Choose **All** or use **Selected** to pick adapters for Android and iOS separately. Choose **Disabled** for the base SDK.
2. With **All** or Google selected, set `google_app_id` to your own Google App ID on the platform you export.
3. Configure the networks and ad units in your [Yandex Advertising Network account](https://ads.yandex.com/helpcenter/en/monetization/yandex-mediation/setup), then export again. Godot adds the selected dependencies.

For additional iOS SKAdNetwork identifiers, use **Additional Plist Content** in your export preset.

## Upgrade, disable or remove

- **Upgrade.** Back up your project. Use the previous package manifest to identify files it installed and keep your own modifications separately. Disable the editor and iOS preset registrations, remove the old package's owned files, extract the new ZIP, then re-enable the registrations and export again.
- **Disable.** Turn off **YandexMobileAds** in Project Settings and in each iOS export preset. Export into a fresh output directory so the generated project uses the updated registrations.
- **Remove.** First remove your app's references to the plugin's scripts/classes and disable the registrations. Remove only files owned by the package under `addons/yandex_mobile_ads/`, `ios/plugins/yandex_mobile_ads/`, and, for older packages that installed it, `tools/configure_ios_project.rb`. Retain other addons and tools. If you maintain an existing Xcode project manually, remove the plugin bridge link and the base and mediation Swift package products added to this app target. Remove their repository references only when no target or product still uses them. Preserve host-owned dependencies and plist entries. Keep the bundle ID, signing settings and other package references.
