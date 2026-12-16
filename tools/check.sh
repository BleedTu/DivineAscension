#!/usr/bin/env bash
# One command for every check while building a feature. Prints only a short summary and the failures.
#
#   tools/check.sh quick   import, lint, content and every test except whole AI games (about 30 s): after
#                          each change
#   tools/check.sh full    everything, whole AI games included (about 2 to 3 min): once before each commit
#   tools/check.sh <name>  import, lint and only the test files whose name contains <name> (e.g. spells)
#
# Set GODOT to the Godot executable (default: the one on the desktop). Exits non-zero on any failure.
set -uo pipefail

GODOT="${GODOT:-/c/Users/Anwender/Desktop/Godot_v4.7.2-stable_win64.exe}"
cd "$(dirname "$0")/.."
mode="${1:-quick}"
started=$(date +%s)
failed=0

# New class_name scripts and art must be imported before anything can use them; skipped when no script or
# picture changed since the last check.
stamp=.godot/check_import_stamp
if [ ! -f "$stamp" ] || [ -n "$(find core game tools tests ai assets addons -newer "$stamp" \( -name '*.gd' -o -name '*.png' \) -print -quit 2>/dev/null)" ]; then
	"$GODOT" --headless --path . --import >/dev/null 2>&1 || true
	mkdir -p .godot && touch "$stamp"
fi

# Lint runs alongside the tests.
lint_log=$(mktemp)
(GODOT="$GODOT" bash tools/lint.sh >"$lint_log" 2>&1; echo $? >>"$lint_log") &
lint_pid=$!

case "$mode" in
	quick) args=(-gdir=res://tests/unit) ;;
	full) args=(-gdir=res://tests/unit,res://tests/slow) ;;
	*) args=(-gdir=res://tests/unit,res://tests/slow -gselect="$mode") ;;
esac

log=$(mktemp)
"$GODOT" --headless --path . -s res://addons/gut/gut_cmdln.gd -gconfig= -ginclude_subdirs -gprefix=test_ -gsuffix=.gd \
	-glog=1 -gexit "${args[@]}" >"$log" 2>&1
tests=$(grep -E "^Tests +[0-9]+" "$log" | grep -oE "[0-9]+" | head -1)
passing=$(grep -E "^Passing Tests +[0-9]+" "$log" | grep -oE "[0-9]+" | head -1)
if [ -z "$tests" ] || [ "${tests:-0}" != "${passing:-x}" ]; then
	failed=1
	echo "TESTS FAILED: ${passing:-0} of ${tests:-?} passed"
	# The failures, with the test and file they belong to, without colour codes.
	sed -E 's/\x1b\[[0-9;]*m//g' "$log" | grep -E "^res://|^- test_|\[Failed\]|SCRIPT ERROR|^ +at: " \
		| awk '/= Run Summary/{s=1} {print}' | grep -B2 -A1 "\[Failed\]\|SCRIPT ERROR" | grep -v "^--$" | head -40
fi
rm -f "$log"

wait "$lint_pid"
if [ "$(tail -1 "$lint_log")" != "0" ]; then
	echo "LINT FAILED"
	sed '$d' "$lint_log" | grep -v "^Linted" | head -20
	failed=1
fi
rm -f "$lint_log"

elapsed=$(( $(date +%s) - started ))
if [ "$failed" = 0 ]; then
	echo "OK ($mode): lint clean, ${passing} of ${tests} tests passed in ${elapsed}s"
else
	echo "FAILED ($mode) after ${elapsed}s"
fi
exit "$failed"
