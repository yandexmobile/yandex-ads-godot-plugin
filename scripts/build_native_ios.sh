#!/usr/bin/env bash
set -euo pipefail

usage() {
    cat <<'HELP'
Usage: build_native_ios.sh --godot-source-dir ABSOLUTE_DIR --sdk-xcframework ABSOLUTE_DIR --output-dir ABSOLUTE_DIR
Requires caller-prepared Godot 4.7.2 source and YandexMobileAds 8.8.1
XCFramework, plus process-local DEVELOPER_DIR with Xcode/iOS SDK 27.2.
Input identity beyond source version metadata is the caller's responsibility. Produces YandexMobileAds.release.xcframework and yandex_mobile_ads.gdip.
HELP
}
source_dir=
sdk_xcframework=
output_dir=
while (( $# )); do
    case "$1" in
        --help) usage; exit 0 ;;
        --godot-source-dir|--sdk-xcframework|--output-dir)
            (( $# >= 2 )) || { usage >&2; exit 2; }
            case "$1" in
                --godot-source-dir) source_dir=$2 ;;
                --sdk-xcframework) sdk_xcframework=$2 ;;
                --output-dir) output_dir=$2 ;;
            esac
            shift 2 ;;
        *) usage >&2; printf 'Unsupported argument: %s\n' "$1" >&2; exit 2 ;;
    esac
done
[[ "$source_dir" == /* && "$sdk_xcframework" == /* && "$output_dir" == /* ]] || { usage >&2; exit 2; }
[[ -d "$source_dir" && ! -L "$source_dir" && -d "$sdk_xcframework" && ! -L "$sdk_xcframework" && ! -L "$output_dir" ]] || { printf 'Invalid native input/output directory\n' >&2; exit 1; }
[[ -n "${DEVELOPER_DIR:-}" ]] || { printf 'DEVELOPER_DIR is required\n' >&2; exit 1; }

check_input() {
    local file=$1
    [[ -f "$file" && ! -L "$file" ]] || { printf 'Missing or symlinked input: %s\n' "$file" >&2; exit 1; }
}
check_input "$source_dir/version.py"
check_input "$source_dir/core/config/engine.h"
check_input "$source_dir/core/object/message_queue.h"
check_input "$sdk_xcframework/Info.plist"
check_input "$sdk_xcframework/ios-arm64/YandexMobileAds.framework/Headers/YandexMobileAds-Swift.h"
check_input "$sdk_xcframework/ios-arm64_x86_64-simulator/YandexMobileAds.framework/Headers/YandexMobileAds-Swift.h"
python3 - "$source_dir/version.py" <<'PY_VERSION'
import ast
import sys
from pathlib import Path

assignments = {}
for node in ast.parse(Path(sys.argv[1]).read_text()).body:
    if isinstance(node, ast.Assign) and isinstance(node.value, ast.Constant):
        for target in node.targets:
            if isinstance(target, ast.Name):
                assignments[target.id] = node.value.value
if tuple(assignments.get(name) for name in ("major", "minor", "patch", "status")) != (4, 7, 2, "stable"):
    raise SystemExit("Godot source version differs from required 4.7.2 stable")
PY_VERSION
[[ $(xcrun --sdk iphoneos --show-sdk-version) == 27.2 && $(xcrun --sdk iphonesimulator --show-sdk-version) == 27.2 ]] || { printf 'Godot iOS bridge requires the iOS 27.2 SDK and simulator SDK\n' >&2; exit 1; }

root_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)
source_files=(
    "$root_dir/native/ios/yandex_mobile_ads.mm"
    "$root_dir/native/ios/common/ad_request_mapper.mm"
    "$root_dir/native/ios/fullscreen/fullscreen_ads.mm"
    "$root_dir/native/ios/lifecycle/ios_foreground_cycle.mm"
    "$root_dir/native/ios/banner/banner_bridge.mm"
    "$root_dir/native/ios/banner/banner_carrier.mm"
    "$root_dir/native/ios/banner/banner_ad.mm"
)
for source_file in "${source_files[@]}"; do check_input "$source_file"; done
parent_dir=$(dirname "$output_dir")
[[ -d "$parent_dir" && ! -L "$parent_dir" ]] || { printf 'Output parent must exist and not be a symlink\n' >&2; exit 1; }
if [[ -e "$output_dir" ]]; then
    [[ -d "$output_dir" && -f "$output_dir/.build_manifest.sha256" ]] || { printf 'Unowned iOS output exists\n' >&2; exit 1; }
    python3 - "$output_dir" <<'PY'
from pathlib import Path
import hashlib,sys
root=Path(sys.argv[1])
manifest=root/'.build_manifest.sha256'
actual=[]
for p in sorted(root.rglob('*')):
    if p.is_symlink(): raise SystemExit('Symlink in owned iOS output')
    if p.is_file() and p != manifest:
        actual.append(hashlib.sha256(p.read_bytes()).hexdigest()+'  '+p.relative_to(root).as_posix())
if manifest.read_text().splitlines() != actual: raise SystemExit('Owned iOS output was modified')
PY
fi

stage=$(mktemp -d "$parent_dir/.native_ios_stage.XXXXXX")
trap 'rm -rf "$stage"' EXIT
mkdir -p "$stage/generated/core/extension" "$stage/generated/core/object" "$stage/device" "$stage/simulator-arm64" "$stage/simulator-x86_64" "$stage/deliver"
python3 - "$source_dir" "$stage/generated" <<'PY'
from pathlib import Path
import sys
source=Path(sys.argv[1]); target=Path(sys.argv[2])
sys.path.insert(0,str(source))
sys.path.insert(0,str(source/'core/extension'))
from core.extension import make_interface_header
from core import core_builders
from core.object import make_virtuals
make_interface_header.run([target/'core/extension/gdextension_interface.gen.h'],[source/'core/extension/gdextension_interface.json'],None)
make_virtuals.run([target/'core/object/gdvirtual.gen.h'],[],None)
class EmptyDisabledClasses:
    def read(self): return []
core_builders.disabled_class_builder([target/'core/disabled_classes.gen.h'],[EmptyDisabledClasses()],None)
PY

compile_one() {
    local kind=$1
    local arch=$2
    local target=$3
    local sdk_name=$4
    local sdk_slice=$5
    local deploy_flag=$6
    local output="$stage/$kind"
    local sdk_path
    sdk_path=$(xcrun --sdk "$sdk_name" --show-sdk-path)
    local objects=()
    for source_file in "${source_files[@]}"; do
        local object="$output/$(basename "${source_file%.mm}").o"
        xcrun clang++ -c -x objective-c++ -std=gnu++17 -O2 -DNDEBUG -fobjc-arc -fmodules -fcxx-modules \
        "-fmodules-cache-path=$stage/module-cache/$kind" -fno-exceptions -fvisibility=hidden -fblocks -Werror=return-type \
        -arch "$arch" -target "$target" "$deploy_flag" -isysroot "$sdk_path" \
        -F "$sdk_xcframework/$sdk_slice" -I "$stage/generated" -I "$source_dir" -I "$source_dir/platform/ios" -I "$root_dir/native/ios" \
        -DIOS_ENABLED -DAPPLE_EMBEDDED_ENABLED -DUNIX_ENABLED -DCOREAUDIO_ENABLED -DPTRCALL_ENABLED \
        "$source_file" -o "$object"
        objects+=("$object")
    done
    /usr/bin/ar rcs "$output/libYandexMobileAds.a" "${objects[@]}"
}
compile_one device arm64 arm64-apple-ios15.0 iphoneos ios-arm64 -miphoneos-version-min=15.0
compile_one simulator-arm64 arm64 arm64-apple-ios15.0-simulator iphonesimulator ios-arm64_x86_64-simulator -mios-simulator-version-min=15.0
compile_one simulator-x86_64 x86_64 x86_64-apple-ios15.0-simulator iphonesimulator ios-arm64_x86_64-simulator -mios-simulator-version-min=15.0
/usr/bin/lipo -create "$stage/simulator-arm64/libYandexMobileAds.a" "$stage/simulator-x86_64/libYandexMobileAds.a" -output "$stage/libYandexMobileAds.simulator.a"
/usr/bin/lipo -info "$stage/libYandexMobileAds.simulator.a"
xcodebuild -create-xcframework -library "$stage/device/libYandexMobileAds.a" -library "$stage/libYandexMobileAds.simulator.a" -output "$stage/deliver/YandexMobileAds.release.xcframework"
cp "$root_dir/native/ios/yandex_mobile_ads.gdip" "$stage/deliver/yandex_mobile_ads.gdip"
python3 - "$stage/deliver" <<'PY'
from pathlib import Path
import hashlib,sys
root=Path(sys.argv[1])
lines=[]
for p in sorted(root.rglob('*')):
    if p.is_file(): lines.append(hashlib.sha256(p.read_bytes()).hexdigest()+'  '+p.relative_to(root).as_posix())
(root/'.build_manifest.sha256').write_text('\n'.join(lines)+'\n')
PY
if [[ -e "$output_dir" ]]; then mv "$output_dir" "$stage/previous"; fi
if ! mv "$stage/deliver" "$output_dir"; then
    if [[ -e "$stage/previous" ]]; then mv "$stage/previous" "$output_dir"; fi
    exit 1
fi
printf 'Built %s\n' "$output_dir"
