#!/usr/bin/env bash
set -euo pipefail

if [[ $# -lt 2 || $# -gt 3 ]]; then
    echo "Usage: $0 <xccov-report.json> <coverage-baseline.json> [source-coverage.json]" >&2
    exit 64
fi
script_dir="$(cd "$(dirname "$0")" && pwd)"
report="$1"
if [[ $# == 3 ]]; then
    combined="$(mktemp)"
    trap 'rm -f "$combined"' EXIT
    jq -e --slurpfile source "$3" '
        .targets += [{
            name: "First-party Swift source lines",
            coveredLines: $source[0].covered,
            executableLines: $source[0].executable
        }]' "$report" > "$combined"
    report="$combined"
fi
targets="$(jq -er -L "$script_dir" 'include "coverage_targets"; coverage_targets[] | [.target,.minimumLineCoverage] | @tsv' "$2")"
while IFS=$'\t' read -r target minimum; do
    if ! fraction="$(jq -er --arg target "$target" '
        [.targets[] | select(.name == $target)] | select(length == 1) | first |
        select(.executableLines > 0 and (.coveredLines | type == "number") and
               (.coveredLines >= 0 and .coveredLines <= .executableLines)) |
        .coveredLines / .executableLines' "$report")"; then
        echo "Coverage target not found: $target (or missing valid executable line counts)" >&2
        exit 1
    fi
    coverage="$(awk -v fraction="$fraction" 'BEGIN { printf "%.4f", fraction * 100 }')"
    required="$(awk -v minimum="$minimum" 'BEGIN { printf "%.4f", minimum }')"
    if [[ -n "${GITHUB_STEP_SUMMARY:-}" ]]; then
        printf '%s — %s%% line coverage, minimum %s%%\n\n' "$target" "$coverage" "$required" >> "$GITHUB_STEP_SUMMARY"
    fi
    if [[ "$target" == "EksilikApp.app" && -n "${GITHUB_OUTPUT:-}" ]]; then
        printf 'line_coverage=%s\n' "$coverage" >> "$GITHUB_OUTPUT"
    fi
    if ! jq -en --argjson f "$fraction" --argjson m "$minimum" '$f >= $m / 100' >/dev/null; then
        echo "Coverage gate failed: $coverage% < $required% ($target)" >&2
        exit 1
    fi
    echo "Coverage gate passed: $coverage% >= $required% ($target)"
done <<< "$targets"
