#!/usr/bin/env bash
set -euo pipefail

repo_root="${1:-${CI_PRIMARY_REPOSITORY_PATH:-$(git rev-parse --show-toplevel)}}"
xcodegen_binary="${XCODEGEN_BINARY:-}"

if [[ -z "$xcodegen_binary" ]]; then
    xcodegen_url="https://github.com/yonaskolb/XcodeGen/releases/download/2.46.0/xcodegen.artifactbundle.zip"
    xcodegen_sha256="ef6d0a23bfb7393387f98e321ffd78a487231172e2e78c48d3c26275c263fd0c"
    archive_directory="xcodegen.artifactbundle/xcodegen-2.46.0-macosx/bin"
    tools_directory="${CI_DERIVED_DATA_PATH:-${TMPDIR:-/tmp}}/eksilik-xcode-cloud-tools"
    xcodegen_binary="$tools_directory/xcodegen"

    if [[ ! -x "$xcodegen_binary" ]]; then
        bash "$repo_root/.github/scripts/install_verified_zip_tree.sh" \
            "$xcodegen_url" \
            "$xcodegen_sha256" \
            "$archive_directory" \
            "$tools_directory"
    fi
fi

[[ -x "$xcodegen_binary" ]] || {
    echo "Xcode Cloud bootstrap failed: XcodeGen is unavailable" >&2
    exit 1
}

project_package_lock="$repo_root/EksilikApp.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
[[ -f "$project_package_lock" ]] || {
    echo "Xcode Cloud bootstrap failed: project Package.resolved is missing" >&2
    exit 1
}

saved_lock=$(mktemp "${TMPDIR:-/tmp}/eksilik-cloud-lock.XXXXXXXX")
cp "$project_package_lock" "$saved_lock"
restore_package_lock() {
    if ! cmp -s "$saved_lock" "$project_package_lock"; then
        mkdir -p "$(dirname "$project_package_lock")"
        cp "$saved_lock" "$project_package_lock"
    fi
    rm -f "$saved_lock"
}
trap restore_package_lock EXIT

"$xcodegen_binary" generate \
    --spec "$repo_root/project.yml" \
    --project "$repo_root"

[[ -s "$repo_root/EksilikApp.xcodeproj/project.pbxproj" ]] || {
    echo "Xcode Cloud bootstrap failed: generated project is missing" >&2
    exit 1
}

echo "Xcode Cloud project generated"
