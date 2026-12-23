#!/usr/bin/env bash
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
fixture=$(mktemp -d "${TMPDIR:-/tmp}/eksilik-cloud.XXXXXXXX")
fixture=$(cd "$fixture" && pwd -P)
trap 'rm -rf "$fixture"' EXIT
repo="$fixture/repository with spaces"
hooks="$repo/.github/scripts"
product="$repo/EksilikApp.xcodeproj"
resolved="$product/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
hook="$repo/ci_scripts/ci_post_clone.sh"
mkdir -p "$hooks" "$repo/ci_scripts" "$(dirname "$resolved")"
cp "$root/ci_scripts/ci_post_clone.sh" "$hook"
cp "$root/.github/scripts/bootstrap_xcode_cloud.sh" "$hooks/"
printf 'name: Fixture\n' > "$repo/project.yml"
printf '{"pins":[],"version":2}\n' > "$fixture/reviewed"
cp "$fixture/reviewed" "$resolved"
git -C "$repo" init -q

unset XCODEGEN_BINARY CI_PRIMARY_REPOSITORY_PATH GENERATOR_BEHAVIOR
export CI_DERIVED_DATA_PATH="$fixture/derived"
export FIXTURE_REPO="$repo" FIXTURE_GENERATOR="$fixture/xcodegen" FIXTURE_CALLS="$fixture/installation"
cat > "$fixture/xcodegen" <<'GENERATOR'
#!/usr/bin/env bash
set -euo pipefail
[[ "$#" == 5 && "$1" == generate && "$2" == --spec && "$3" == "$FIXTURE_REPO/project.yml" ]]
[[ "$4" == --project && "$5" == "$FIXTURE_REPO" && -s "$3" ]]
project="$5/EksilikApp.xcodeproj"
lock="$project/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
mkdir -p "$project"
printf 'fixture project\n' > "$project/project.pbxproj"
case "${GENERATOR_BEHAVIOR:-normal}" in
    change-lock) printf '{"pins":[],"version":999}\n' > "$lock" ;;
    remove-lock) rm "$lock" ;;
    fail-mid-generation) rm "$lock"; exit 23 ;;
    missing-project) rm "$project/project.pbxproj" ;;
    empty-project) : > "$project/project.pbxproj" ;;
esac
GENERATOR
chmod +x "$fixture/xcodegen"
cat > "$hooks/install_verified_zip_tree.sh" <<'INSTALL'
#!/usr/bin/env bash
set -euo pipefail
[[ "$#" == 4 ]]
[[ "$1" == 'https://github.com/yonaskolb/XcodeGen/releases/download/2.46.0/xcodegen.artifactbundle.zip' ]]
[[ "$2" == 'ef6d0a23bfb7393387f98e321ffd78a487231172e2e78c48d3c26275c263fd0c' ]]
[[ "$3" == 'xcodegen.artifactbundle/xcodegen-2.46.0-macosx/bin' ]]
mkdir -p "$4"
cp "$FIXTURE_GENERATOR" "$4/xcodegen"
printf 'installed\n' >> "$FIXTURE_CALLS"
INSTALL

# Exercise both Xcode Cloud's explicit path and local Git root discovery.
(cd "$fixture" && CI_PRIMARY_REPOSITORY_PATH="$repo" bash "$hook")
(cd "$repo/ci_scripts" && unset CI_PRIMARY_REPOSITORY_PATH && bash "$hook")
[[ "$(wc -l < "$FIXTURE_CALLS")" -eq 1 ]]
export XCODEGEN_BINARY="$FIXTURE_GENERATOR" CI_PRIMARY_REPOSITORY_PATH="$repo"
for behavior in change-lock remove-lock; do
    GENERATOR_BEHAVIOR="$behavior" bash "$hook"
    cmp "$resolved" "$fixture/reviewed"
done
if GENERATOR_BEHAVIOR=fail-mid-generation bash "$hook"; then exit 1; else result=$?; fi
[[ "$result" == 23 ]]
cmp "$resolved" "$fixture/reviewed"
for behavior in missing-project empty-project; do
    if GENERATOR_BEHAVIOR="$behavior" bash "$hook"; then exit 1; fi
done
if XCODEGEN_BINARY="$fixture/missing-tool" bash "$hook"; then exit 1; fi
rm "$resolved"
if bash "$hook"; then exit 1; fi
echo "PASS: Xcode Cloud bootstrap contract"
