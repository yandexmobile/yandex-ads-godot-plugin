#!/usr/bin/env bash
set -euo pipefail

usage() {
    cat <<'HELP'
Usage: build_native_android.sh --godot-template-dir ABSOLUTE_DIR --output-dir ABSOLUTE_DIR
Requires Java 17, ANDROID_HOME, GRADLE_USER_HOME and the exact Godot 4.7.2
Android build template with its release AAR. Caller prepares matching
inputs; the script checks required files and Gradle version, not artifact
identity. Produces yandex-mobile-ads.aar.
HELP
}

template_dir=
output_dir=
while (( $# )); do
    case "$1" in
        --help) usage; exit 0 ;;
        --godot-template-dir|--output-dir)
            (( $# >= 2 )) || { usage >&2; exit 2; }
            if [[ "$1" == --godot-template-dir ]]; then template_dir=$2; else output_dir=$2; fi
            shift 2 ;;
        *) usage >&2; printf 'Unsupported argument: %s\n' "$1" >&2; exit 2 ;;
    esac
done
[[ "$template_dir" == /* && "$output_dir" == /* ]] || { usage >&2; exit 2; }
[[ -d "$template_dir" && ! -L "$template_dir" ]] || { printf 'Invalid template directory\n' >&2; exit 1; }
[[ ! -L "$output_dir" ]] || { printf 'Output directory is a symlink\n' >&2; exit 1; }
[[ -n "${ANDROID_HOME:-}" && -n "${GRADLE_USER_HOME:-}" ]] || { printf 'ANDROID_HOME and GRADLE_USER_HOME are required\n' >&2; exit 1; }

root_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)
wrapper="$template_dir/gradlew"
wrapper_jar="$template_dir/gradle/wrapper/gradle-wrapper.jar"
wrapper_properties="$template_dir/gradle/wrapper/gradle-wrapper.properties"
godot_aar="$template_dir/libs/release/godot-lib.template_release.aar"
[[ -f "$wrapper" && -f "$wrapper_jar" && -f "$wrapper_properties" && -f "$godot_aar" ]] || { printf 'Matching Godot template wrapper or release AAR is missing\n' >&2; exit 1; }
[[ ! -L "$wrapper" && ! -L "$wrapper_jar" && ! -L "$wrapper_properties" && ! -L "$godot_aar" ]] || { printf 'Template input symlink is unsupported\n' >&2; exit 1; }
grep -Fq 'gradle-8.11.1-bin.zip' "$wrapper_properties" || { printf 'Godot Gradle version differs from 8.11.1\n' >&2; exit 1; }

mkdir -p "$output_dir"
output="$output_dir/yandex-mobile-ads.aar"
owner="$output_dir/.yandex-mobile-ads.aar.sha256"
if [[ -e "$output" || -e "$owner" ]]; then
    [[ -f "$output" && -f "$owner" && ! -L "$output" && ! -L "$owner" ]] || { printf 'Output ownership record disagrees with existing artifact\n' >&2; exit 1; }
    [[ $(cat "$owner") == "$(shasum -a 256 "$output" | cut -d ' ' -f 1)" ]] || { printf 'Existing Android artifact was modified; refusing overwrite\n' >&2; exit 1; }
fi
stage=$(mktemp -d "$output_dir/.native_android_stage.XXXXXX")
trap 'rm -rf "$stage"' EXIT
/bin/sh "$wrapper" -p "$root_dir/native/android" assembleRelease --no-daemon \
    "-PgodotAar=$godot_aar" "-PnativeBuildDir=$stage/build"
built="$stage/build/outputs/aar/YandexMobileAdsGodot-release.aar"
[[ -s "$built" ]] || { printf 'Android library build produced no AAR\n' >&2; exit 1; }
cp "$built" "$stage/yandex-mobile-ads.aar"
shasum -a 256 "$stage/yandex-mobile-ads.aar" | cut -d ' ' -f 1 > "$stage/owner"
mv "$stage/yandex-mobile-ads.aar" "$output"
mv "$stage/owner" "$owner"
printf 'Built %s\n' "$output"
