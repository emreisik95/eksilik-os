#!/usr/bin/env bash
set -euo pipefail

repo_root="${1:-$(git rev-parse --show-toplevel)}"
cd "$repo_root"

fail() {
    echo "Repository contract failed: $1" >&2
    exit 1
}

required_files=(
    .swiftlint.yml
    .swiftlint-baseline.json
    .github/scripts/materialize_swiftlint_baseline.sh
    .github/scripts/test_swiftlint_baseline.sh
    .github/scripts/check_quality_baseline_changes.sh
    .github/scripts/test_quality_baseline_contract.sh
    .github/CODEOWNERS
    .github/coverage-baseline.json
    .github/pull_request_template.md
    .github/ISSUE_TEMPLATE/bug_report.yml
    .github/ISSUE_TEMPLATE/feature_request.yml
    .github/ISSUE_TEMPLATE/config.yml
    .github/workflows/build.yml
    .github/workflows/codeql.yml
    .github/workflows/device-build.yml
    .github/workflows/app-store-release.yml
    .github/scripts/bootstrap_xcode_cloud.sh
    .github/scripts/test_xcode_cloud_bootstrap.sh
    ci_scripts/ci_post_clone.sh
    EksilikApp.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved
    CODE_OF_CONDUCT.md
    CONTRIBUTING.md
    README.md
    SECURITY.md
    SUPPORT.md
)

for path in "${required_files[@]}"; do
    [[ -s "$path" ]] || fail "$path is missing or empty"
done

ruby .github/scripts/check_workflow_policy.rb

build_workflow=".github/workflows/build.yml"
grep -Fq -- '-enableCodeCoverage YES' "$build_workflow" || fail "CI must enable Xcode coverage"
grep -Fq 'check_coverage.sh' "$build_workflow" || fail "CI must enforce the coverage baseline"
grep -Fq 'check_tdd_contract.sh' "$build_workflow" || fail "CI must enforce the TDD change contract"
grep -Fq 'check_quality_baseline_changes.sh' "$build_workflow" \
    || fail "quality baselines must not be weakened by a pull request"
grep -Fq 'test_repository_contract.sh' "$build_workflow" || fail "CI must enforce repository policy"
grep -Fq 'name: Quality Gate' "$build_workflow" || fail "CI must expose a stable Quality Gate"
grep -Fq 'swiftlint lint --strict' "$build_workflow" || fail "SwiftLint must run in strict mode"
grep -Fq 'materialize_swiftlint_baseline.sh' "$build_workflow" \
    || fail "SwiftLint baseline must be portable across checkout paths"
# The workflow must contain the literal runner expression.
# shellcheck disable=SC2016
grep -Fq -- '--baseline "$RUNNER_TEMP/swiftlint-baseline.json"' "$build_workflow" \
    || fail "SwiftLint must reject violations added after the reviewed baseline"
if grep -Fq 'SwiftLint not installed, skipping' "$build_workflow"; then
    fail "SwiftLint may not silently skip"
fi

codeql_workflow=".github/workflows/codeql.yml"
grep -Fq 'build-mode: manual' "$codeql_workflow" || fail "CodeQL must use a manual Swift build"
grep -Fq 'xcodegen generate' "$codeql_workflow" || fail "CodeQL must generate the Xcode project"

release_workflow=".github/workflows/app-store-release.yml"
grep -Fq "github.ref == 'refs/heads/main'" "$release_workflow" || fail "releases must be main-only"
grep -Fq 'environment: app-store-production' "$release_workflow" || fail "releases must use the protected environment"
if grep -Fq 'actions/upload-artifact' "$release_workflow"; then
    fail "signed release artifacts may not be published by Actions"
fi

grep -Fq 'Red test evidence' .github/pull_request_template.md || fail "PR template must request red evidence"
grep -Fq 'Green test evidence' .github/pull_request_template.md || fail "PR template must request green evidence"
grep -Fq 'minimumLineCoverage' .github/coverage-baseline.json || fail "coverage baseline is invalid"

xcode_cloud_bootstrap=".github/scripts/bootstrap_xcode_cloud.sh"
grep -Fq 'ef6d0a23bfb7393387f98e321ffd78a487231172e2e78c48d3c26275c263fd0c' "$xcode_cloud_bootstrap" \
    || fail "Xcode Cloud must verify the pinned XcodeGen archive"
grep -Fq 'xcodegen-2.46.0-macosx/bin' "$xcode_cloud_bootstrap" \
    || fail "Xcode Cloud must use the reviewed XcodeGen binary"
grep -Fq "\"\$xcodegen_binary\" generate" "$xcode_cloud_bootstrap" \
    || fail "Xcode Cloud must generate the project before the build"
grep -Fq -- "--spec \"\$repo_root/project.yml\"" "$xcode_cloud_bootstrap" \
    || fail "Xcode Cloud must generate from the reviewed project spec"
project_package_lock='EksilikApp.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved'
grep -Fq 'project Package.resolved is missing' "$xcode_cloud_bootstrap" \
    || fail "Xcode Cloud must verify the reviewed Swift package resolution"
git ls-files --error-unmatch "$project_package_lock" >/dev/null 2>&1 \
    || fail "the Xcode project package resolution must be versioned"
grep -Fq '"identity" : "keychainaccess"' "$project_package_lock" \
    || fail "the resolved package graph must include KeychainAccess"
grep -Fq 'bootstrap_xcode_cloud.sh' ci_scripts/ci_post_clone.sh \
    || fail "Xcode Cloud post-clone must invoke the verified bootstrap"

echo "PASS: repository excellence contract"
