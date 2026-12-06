#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
checker="$repo_root/.github/scripts/check_coverage.sh"
[[ -f "$checker" ]] || { echo "Missing policy implementation: $checker" >&2; exit 127; }
fixture_dir="$(mktemp -d "${TMPDIR:-/tmp}/eksilik-coverage-test.XXXXXX")"
trap 'rm -rf "$fixture_dir"' EXIT

baseline="$fixture_dir/baseline.json"
passing_report="$fixture_dir/passing.json"
failing_report="$fixture_dir/failing.json"
missing_target_report="$fixture_dir/missing-target.json"

printf '%s\n' '{"target":"EksilikApp.app","minimumLineCoverage":42.5}' > "$baseline"
printf '%s\n' '{"targets":[{"name":"EksilikApp.app","coveredLines":425,"executableLines":1000}]}' > "$passing_report"
printf '%s\n' '{"targets":[{"name":"EksilikApp.app","coveredLines":424,"executableLines":1000}]}' > "$failing_report"
printf '%s\n' '{"targets":[{"name":"EksilikWidget.appex","lineCoverage":0.99}]}' > "$missing_target_report"

bash "$checker" "$passing_report" "$baseline" > "$fixture_dir/passing.out"
grep -Fq 'Coverage gate passed: 42.5000% >= 42.5000%' "$fixture_dir/passing.out"

if bash "$checker" "$failing_report" "$baseline" > "$fixture_dir/failing.out" 2>&1; then
    echo "Expected coverage below the baseline to fail" >&2
    exit 1
fi
grep -Fq 'Coverage gate failed: 42.4000% < 42.5000%' "$fixture_dir/failing.out"

if bash "$checker" "$missing_target_report" "$baseline" > "$fixture_dir/missing.out" 2>&1; then
    echo "Expected a missing app target to fail" >&2
    exit 1
fi
grep -Fq 'Coverage target not found: EksilikApp.app' "$fixture_dir/missing.out"

printf '%s\n' '[{"target":"EksilikApp.app","minimumLineCoverage":42},{"target":"EksilikWidget.appex","minimumLineCoverage":100}]' > "$baseline"
jq '.targets += [{"name":"EksilikWidget.appex","coveredLines":9999999,"executableLines":10000000}]' "$passing_report" > "$failing_report"
if bash "$checker" "$failing_report" "$baseline" > "$fixture_dir/widget.out" 2>&1; then
    echo "Expected the widget below 100% to fail even when its display rounds up" >&2
    exit 1
fi
grep -Fq '(EksilikWidget.appex)' "$fixture_dir/widget.out"
jq '.targets[1].coveredLines = 10000000' "$failing_report" > "$passing_report"
bash "$checker" "$passing_report" "$baseline"
printf '%s\n' '[{"target":"First-party Swift source lines","minimumLineCoverage":80}]' > "$baseline"
printf '%s\n' '{"covered":4,"executable":5}' > "$fixture_dir/source.json"
bash "$checker" "$passing_report" "$baseline" "$fixture_dir/source.json"
printf '%s\n' '{"covered":3,"executable":5}' > "$fixture_dir/source.json"
if bash "$checker" "$passing_report" "$baseline" "$fixture_dir/source.json" > "$fixture_dir/physical.out" 2>&1; then
    echo "Expected missed physical source lines to fail even when product-target thresholds pass" >&2
    exit 1
fi
grep -Fq '60.0000% < 80.0000% (First-party Swift source lines)' "$fixture_dir/physical.out"
echo "PASS: coverage gate contract"
