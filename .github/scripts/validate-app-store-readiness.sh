#!/usr/bin/env bash
set -euo pipefail

fail() {
    echo "App Store readiness failed: $1" >&2
    exit 1
}

release_coordinates="$(ruby .github/scripts/check_release_targets.rb project.yml)"
IFS=$'\t' read -r app_marketing_version app_build_number <<< "$release_coordinates"
grep -Fq '= "emre.isik.Eksilik"' .github/workflows/device-build.yml \
    || fail "device artifact verification must use the existing App Store bundle identifier"
for entitlements in EksilikApp.entitlements EksilikWidget.entitlements; do
    [[ -f "$entitlements" ]] || fail "$entitlements is missing"
    /usr/libexec/PlistBuddy -c 'Print :com.apple.security.application-groups:0' "$entitlements" 2>/dev/null \
        | grep -Fxq 'group.emre.isik.Eksilik' \
        || fail "$entitlements must use the shared Eksilik App Group"
done
[[ -f ExportOptions.plist ]] || fail "ExportOptions.plist is missing"
[[ -f .github/workflows/app-store-release.yml ]] || fail "App Store release workflow is missing"
grep -Fq 'runs-on: macos-26' .github/workflows/app-store-release.yml \
    || fail "App Store releases must use Xcode 26 or later"
grep -Fq "default: \"$app_marketing_version\"" .github/workflows/app-store-release.yml \
    || fail "release workflow version must match project.yml"
grep -Fq "default: \"$app_build_number\"" .github/workflows/app-store-release.yml \
    || fail "release workflow build number must match project.yml"

if [[ ! -f EksilikApp-Info.plist || ! -f EksilikWidget-Info.plist ]]; then
    xcodegen generate >/dev/null
fi

app_version="$(plutil -extract CFBundleShortVersionString raw EksilikApp-Info.plist)"
app_build="$(plutil -extract CFBundleVersion raw EksilikApp-Info.plist)"
widget_version="$(plutil -extract CFBundleShortVersionString raw EksilikWidget-Info.plist)"
widget_build="$(plutil -extract CFBundleVersion raw EksilikWidget-Info.plist)"

# These are literal Xcode build-setting placeholders.
# shellcheck disable=SC2016
[[ "$app_version" == '$(MARKETING_VERSION)' ]] || fail "app version must inherit MARKETING_VERSION"
# shellcheck disable=SC2016
[[ "$app_build" == '$(CURRENT_PROJECT_VERSION)' ]] || fail "app build must inherit CURRENT_PROJECT_VERSION"
# shellcheck disable=SC2016
[[ "$widget_version" == '$(MARKETING_VERSION)' ]] || fail "widget version must inherit MARKETING_VERSION"
# shellcheck disable=SC2016
[[ "$widget_build" == '$(CURRENT_PROJECT_VERSION)' ]] || fail "widget build must inherit CURRENT_PROJECT_VERSION"

[[ "$(plutil -extract ITSAppUsesNonExemptEncryption raw EksilikApp-Info.plist 2>/dev/null || true)" == "false" ]] \
    || fail "encryption exemption must be declared"

privacy_manifest="Resources/PrivacyInfo.xcprivacy"
[[ -f "$privacy_manifest" ]] || fail "PrivacyInfo.xcprivacy is missing"
ruby -ryaml -e '
  resources = YAML.load_file("project.yml").dig("targets", "EksilikWidget", "resources") || []
  exit(resources.any? { |resource| resource["path"] == "EksilikWidget/PrivacyInfo.xcprivacy" } ? 0 : 1)
' || fail "widget target must bundle PrivacyInfo.xcprivacy"
cmp -s "$privacy_manifest" EksilikWidget/PrivacyInfo.xcprivacy \
    || fail "app and widget privacy manifests must stay identical"
[[ "$(plutil -extract NSPrivacyTracking raw "$privacy_manifest")" == "false" ]] \
    || fail "privacy manifest tracking declaration is missing"
plutil -p "$privacy_manifest" | grep -q 'NSPrivacyAccessedAPICategoryUserDefaults' \
    || fail "UserDefaults required-reason declaration is missing"
plutil -p "$privacy_manifest" | grep -q 'CA92.1' \
    || fail "UserDefaults reason CA92.1 is missing"

[[ -s PRIVACY.md ]] || fail "public privacy policy is missing"
[[ -s SUPPORT.md ]] || fail "public support document is missing"
grep -q 'Button(L10n.Entry.reportEntry' Views/Entry/EntryRowView.swift \
    || fail "entry reporting action is missing"
grep -q 'func blockUser(authorId:' Services/EntryService.swift \
    || fail "functional author blocking is missing"

primary_icon="Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png"
primary_width="$(sips -g pixelWidth "$primary_icon" 2>/dev/null | awk '/pixelWidth/ {print $2}')"
primary_height="$(sips -g pixelHeight "$primary_icon" 2>/dev/null | awk '/pixelHeight/ {print $2}')"
primary_alpha="$(sips -g hasAlpha "$primary_icon" 2>/dev/null | awk '/hasAlpha/ {print $2}')"
[[ "$primary_width" == "1024" && "$primary_height" == "1024" ]] \
    || fail "$primary_icon must be 1024x1024"
[[ "$primary_alpha" == "no" ]] || fail "$primary_icon must not contain transparency"

alternate_families=(
    AlternateIcon
    AlternateDictionary
    AlternateNoir
    AlternateTerminal
    AlternateNeon
    AlternateAurora
    AlternateBosphorus
    AlternateForest
    AlternateLemon
    AlternateCoffee
    AlternateGold
    AlternateDepth
    AlternatePixel
    AlternateKlasik
    AlternateTile
    AlternateNazar
    AlternateTea
    AlternateSimit
    AlternatePickle
    AlternateCat
    AlternateVinyl
    AlternateCassette
    AlternateOrigami
    AlternateBauhaus
    AlternateSpace
    AlternateGlass
)
(( ${#alternate_families[@]} >= 12 )) || fail "at least twelve alternate app icons are required"

for family in "${alternate_families[@]}"; do
    grep -Fq "iconName: \"$family\"" Core/Presentation/AppIconPresentationPolicy.swift \
        || fail "$family must be selectable in AppIconPresentationPolicy"
    for scale in 1 2 3; do
        file="Resources/AlternateIcons/${family}@${scale}x.png"
        expected=$((60 * scale))
        width="$(sips -g pixelWidth "$file" 2>/dev/null | awk '/pixelWidth/ {print $2}')"
        height="$(sips -g pixelHeight "$file" 2>/dev/null | awk '/pixelHeight/ {print $2}')"
        alpha="$(sips -g hasAlpha "$file" 2>/dev/null | awk '/hasAlpha/ {print $2}')"
        [[ "$width" == "$expected" && "$height" == "$expected" ]] \
            || fail "$file must be ${expected}x${expected}"
        [[ "$alpha" == "no" ]] || fail "$file must not contain transparency"
    done

    for ipad_file in \
        "Resources/AlternateIcons/${family}~ipad.png:76" \
        "Resources/AlternateIcons/${family}@2x~ipad.png:152"; do
        file="${ipad_file%:*}"
        expected="${ipad_file##*:}"
        [[ -f "$file" ]] || fail "$file is missing"
        width="$(sips -g pixelWidth "$file" 2>/dev/null | awk '/pixelWidth/ {print $2}')"
        height="$(sips -g pixelHeight "$file" 2>/dev/null | awk '/pixelHeight/ {print $2}')"
        alpha="$(sips -g hasAlpha "$file" 2>/dev/null | awk '/hasAlpha/ {print $2}')"
        [[ "$width" == "$expected" && "$height" == "$expected" ]] \
            || fail "$file must be ${expected}x${expected}"
        [[ "$alpha" == "no" ]] || fail "$file must not contain transparency"
    done

    /usr/libexec/PlistBuddy \
        -c "Print :CFBundleIcons:CFBundleAlternateIcons:${family}:CFBundleIconFiles:0" \
        EksilikApp-Info.plist 2>/dev/null | grep -Fxq "$family" \
        || fail "CFBundleIcons must reference $family"
    /usr/libexec/PlistBuddy \
        -c "Print :CFBundleIcons~ipad:CFBundleAlternateIcons:${family}:CFBundleIconFiles:0" \
        EksilikApp-Info.plist 2>/dev/null | grep -Fxq "$family" \
        || fail "CFBundleIcons~ipad must reference $family"
done

release_metadata="metadata/version/$app_marketing_version/tr.json"
[[ -f "$release_metadata" ]] || fail "Turkish $app_marketing_version release metadata is missing"
jq -e '.whatsNew | length > 0 and length <= 4000' "$release_metadata" >/dev/null \
    || fail "$app_marketing_version What's New must be between 1 and 4000 characters"
jq -e '.promotionalText | length <= 170' "$release_metadata" >/dev/null \
    || fail "$app_marketing_version promotional text must not exceed 170 characters"

echo "PASS: App Store readiness checks"
