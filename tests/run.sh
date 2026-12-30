#!/usr/bin/env bash
# Run all suites in parallel, or select them by name: ./tests/run.sh roads drive events
# Built-in suites live in tests/regression.gd; every tests/suites/<name>.gd adds one.
# JOBS limits the number of simultaneous engines (default: number of CPU cores).
set -euo pipefail

cd "$(dirname "$0")/.."
sandbox=$(mktemp -d "${TMPDIR:-/tmp}/redline-check.XXXXXXXX")
trap 'rm -rf -- "$sandbox"' EXIT
export REDLINE_SANDBOX="$sandbox"

# Keep generated UIDs, editor imports and profile writes out of the source tree.
mkdir -p "$sandbox/game"
tar -c --exclude-from=scripts/project-exclude.txt . | tar -x -C "$sandbox/game"
mkdir -p "$sandbox/game/tests" && cp -R tests/. "$sandbox/game/tests/"
rm -f "$sandbox/game/tests/.gdignore"

isolated() { # isolated <name> <command...>: private HOME and save directory
    local box="$sandbox/$1"; shift
    mkdir -p "$box"/{home,data,config,cache}
    HOME="$box/home" XDG_DATA_HOME="$box/data" XDG_CONFIG_HOME="$box/config" \
        XDG_CACHE_HOME="$box/cache" "$@"
}
godot=(timeout "${SUITE_TIMEOUT:-90}s" "${GODOT_BIN:-godot}" --headless --audio-driver Dummy --path "$sandbox/game")
# An existing file stops the editor from generating an Android key with Java on every run.
mkdir -p "$sandbox/import/data/godot/keystores" && touch "$sandbox/import/data/godot/keystores/debug.keystore"
isolated import "${godot[@]}" --import >"$sandbox/import.log" 2>&1 || { cat "$sandbox/import.log"; exit 1; }
if grep -Eq 'SCRIPT ERROR:|Parse Error' "$sandbox/import.log"; then cat "$sandbox/import.log"; exit 1; fi
if [[ ${GODOT_VERBOSE:-0} == 1 ]]; then godot+=(--verbose); fi

if [[ $# -gt 0 ]]; then suites=("$@"); else
    suites=(profile roads cars drive traffic events hud main)
    for file in tests/suites/*.gd; do
        [[ -e $file ]] && suites+=("$(basename "$file" .gd)")
    done
fi

run_suite() {
    local log="$sandbox/$1.log" began=$SECONDS status=0
    isolated "suite-$1" "${godot[@]}" --fixed-fps 60 --script res://tests/regression.gd -- "$1" >"$log" 2>&1 || status=$?
    # A GDScript error can abort just one method, leaving the process exit code at 0.
    if [[ $status != 0 ]] || grep -Eq '^[[:space:]]*(SCRIPT ERROR:|ERROR:|WARNING: .*ObjectDB instance.*leak)' "$log" ||
        ! grep -q '^Completed ' "$log"; then
        echo "---- $1 FAILED (exit $status)"; cat "$log"; touch "$sandbox/failed"
    else
        grep '^NOTE' "$log" || true
        printf 'ok  %-14s %4d checks  %3ds\n' "$1" "$(sed -n 's/^Completed \([0-9]*\) .*/\1/p' "$log")" $((SECONDS - began))
    fi
}
jobs=${JOBS:-$(nproc)}
for suite in "${suites[@]}"; do
    while (( $(jobs -rp | wc -l) >= jobs )); do wait -n || true; done
    run_suite "$suite" &
done
wait
total=0
for suite in "${suites[@]}"; do
    count=$(sed -n 's/^Completed \([0-9]*\) .*/\1/p' "$sandbox/$suite.log" 2>/dev/null || true)
    total=$((total + ${count:-0}))
done
if [[ -e $sandbox/failed ]]; then echo "FAIL: see the output above ($total checks passed in the other suites)."; exit 1; fi
echo "PASS: $total checks across ${#suites[@]} suites completed without engine errors."
