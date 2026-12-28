#!/usr/bin/env bash
# Run all suites, or select them by name: ./tests/run.sh roads drive events
set -euo pipefail

cd "$(dirname "$0")/.."
sandbox=$(mktemp -d "${TMPDIR:-/tmp}/redline-check.XXXXXXXX")
trap 'rm -rf -- "$sandbox"' EXIT
export HOME="$sandbox/home" XDG_DATA_HOME="$sandbox/data"
export XDG_CONFIG_HOME="$sandbox/config" XDG_CACHE_HOME="$sandbox/cache"
mkdir -p "$HOME" "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME" "$sandbox/game/tests"

# Keep generated UIDs, editor imports and profile writes out of the source tree.
shopt -s nullglob
cp -R -- project.godot *.gd *.tscn *.tres *.svg fonts*/ "$sandbox/game/"
cp -- tests/*.gd "$sandbox/game/tests/"
godot=(timeout 90s "${GODOT_BIN:-godot}" --headless --audio-driver Dummy --path "$sandbox/game")
if [[ -d fonts || -f icon.svg ]]; then
    "${godot[@]}" --import >"$sandbox/import.log" 2>&1 || { cat "$sandbox/import.log"; exit 1; }
fi

log="$sandbox/test.log"
if [[ ${GODOT_VERBOSE:-0} == 1 ]]; then godot+=(--verbose); fi
"${godot[@]}" --fixed-fps 60 --quit-after 1800 --script res://tests/regression.gd -- "$@" 2>&1 | tee "$log"
# A GDScript error can abort just one method, leaving the process exit code at 0.
if grep -Eq '^[[:space:]]*(SCRIPT ERROR:|ERROR:|WARNING: .*ObjectDB instance.*leak)' "$log" ||
    ! grep -q '^Completed ' "$log"; then
    exit 1
fi
echo 'PASS: all requested suites completed without engine errors.'
