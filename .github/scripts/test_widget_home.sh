#!/usr/bin/env bash
set -euo pipefail

if [[ $# -lt 2 || $# -gt 4 ]]; then
    echo "Usage: $0 <built simulator EksilikApp.app> <new result.xcresult> [runtime-identifier] [device-type-identifier]" >&2
    exit 64
fi

repo=$(cd "$(dirname "$0")/../.." && pwd)
app=$1
result=$2
runtime=${3:-com.apple.CoreSimulator.SimRuntime.iOS-27-2}
device_type=${4:-com.apple.CoreSimulator.SimDeviceType.iPhone-17}
xcodegen=${XCODEGEN_BIN:-xcodegen}
[[ -d "$app/PlugIns/EksilikWidget.appex" ]] || { echo "Expected the built app and its widget extension" >&2; exit 1; }
[[ ! -e "$result" ]] || { echo "Result bundle already exists: $result" >&2; exit 1; }
[[ -d "$(dirname "$result")" ]] || { echo "Missing result output directory" >&2; exit 1; }
command -v "$xcodegen" >/dev/null || { echo "Set XCODEGEN_BIN to the XcodeGen executable" >&2; exit 1; }

work=$(mktemp -d "${TMPDIR:-/tmp}/eksilik-widget-home.XXXXXXXX")
simulator=''
cleanup() {
    if [[ -n "$simulator" ]]; then
        xcrun simctl shutdown "$simulator" >/dev/null 2>&1 || true
        xcrun simctl delete "$simulator"
    fi
    rm -rf "$work"
}
trap cleanup EXIT

cp -R "$repo/.github/widget-home-smoke/." "$work/"
cp "$repo/EksilikUITests/TopicFixtureServer.swift" "$work/Tests/"
"$xcodegen" generate --spec "$work/project.yml" --project "$work"
name="Eksilik-Widget-Smoke-$(uuidgen)"
simulator=$(xcrun simctl create "$name" "$device_type" "$runtime")
xcrun simctl boot "$simulator"
xcrun simctl bootstatus "$simulator" -b
xcrun simctl install "$simulator" "$app"
xcodebuild test \
    -project "$work/WidgetHomeSmoke.xcodeproj" \
    -scheme WidgetHomeSmoke \
    -destination "platform=iOS Simulator,id=$simulator" \
    -derivedDataPath "$work/DerivedData" \
    -jobs 1 -parallel-testing-enabled NO \
    -resultBundlePath "$result" \
    CODE_SIGNING_ALLOWED=NO OTHER_SWIFT_FLAGS=-j1
